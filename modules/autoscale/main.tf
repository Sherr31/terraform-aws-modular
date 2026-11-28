# Data source for latest Ubuntu AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

locals {
  role_name    = var.instance_role_name != null ? var.instance_role_name : "${var.name}-ecr-role"
  profile_name = var.instance_profile_name != null ? var.instance_profile_name : "${var.name}-instance-profile"

  ecr_registry = "${var.ecr_registry_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  app_image    = "${var.ecr_image_url}:${var.ecr_image_tag}"

  db_enabled = var.db_secret_arn != null
}

# IAM Role for EC2 instances
resource "aws_iam_role" "this" {
  name               = local.role_name
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = merge(var.tags, {
    Name      = local.role_name
    ManagedBy = "Terraform"
    Module    = "autoscale"
  })
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# Attach ECR read-only policy to the instance role
resource "aws_iam_role_policy" "ecr_read_only" {
  name = "${local.role_name}-ecr-read-only"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "ECRAuth"
          Effect   = "Allow"
          Action   = "ecr:GetAuthorizationToken"
          Resource = "*"
        },
        {
          Sid    = "ECRPull"
          Effect = "Allow"
          Action = [
            "ecr:BatchGetImage",
            "ecr:BatchCheckLayerAvailability",
            "ecr:GetDownloadUrlForLayer",
            "ecr:DescribeImages",
            "ecr:DescribeRepositories"
          ]
          Resource = var.ecr_repository_arns
        }
      ],
      local.db_enabled ? [
        {
          Sid      = "ReadDatabaseSecret"
          Effect   = "Allow"
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = var.db_secret_arn
        }
      ] : []
    )
  })
}

# Allow the EC2 instance to connect through AWS Systems Manager
resource "aws_iam_role_policy_attachment" "ssm_managed_instance_core" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Instance profile to attach role to EC2
resource "aws_iam_instance_profile" "this" {
  name = local.profile_name
  role = aws_iam_role.this.name

  tags = merge(var.tags, {
    Name      = local.profile_name
    ManagedBy = "Terraform"
    Module    = "autoscale"
  })
}

# Launch Template
resource "aws_launch_template" "this" {
  name_prefix   = "${var.name}-"
  image_id      = var.ami_id != null ? var.ami_id : data.aws_ami.ubuntu.id
  instance_type = var.instance_type
  key_name      = var.key_name

  iam_instance_profile {
    name = aws_iam_instance_profile.this.name
  }

  network_interfaces {
    associate_public_ip_address = var.associate_public_ip_address
    security_groups             = var.security_group_ids
  }

  monitoring {
    enabled = var.enhanced_monitoring
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/sda1"

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = var.root_volume_type
      encrypted             = var.root_volume_encrypted
      delete_on_termination = true
    }
  }

  user_data = var.user_data != null ? var.user_data : base64encode(<<-EOT
    #!/bin/bash
    set -euxo pipefail

    # Keep bootstrap output in a log file so failures can be debugged after boot.
    install -m 0600 /dev/null /var/log/user-data.log
    exec > >(tee -a /var/log/user-data.log) 2>&1

    # The Ubuntu cloud image ships snapd; it can still be starting on first boot.
    for _ in $(seq 1 10); do
      if snap list amazon-ssm-agent >/dev/null 2>&1; then break; fi
      if snap install amazon-ssm-agent --classic; then break; fi
      sleep 10
    done
    systemctl enable --now snap.amazon-ssm-agent.amazon-ssm-agent.service || true

    # Docker runtime and the tools needed to download and unpack the AWS CLI v2.
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y ca-certificates curl unzip
    apt-get install -y docker.io

    systemctl enable --now docker

    until docker info >/dev/null 2>&1; do
      sleep 2
    done

    # Ubuntu 24.04 has no awscli package candidate, so use the official installer.
    # It installs to /usr/local/bin, which takes precedence over /usr/bin.
    curl -fsSL --retry 3 --retry-delay 2 \
      "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip
    unzip -q /tmp/awscliv2.zip -d /tmp
    /tmp/aws/install --update
    rm -rf /tmp/aws /tmp/awscliv2.zip
    aws --version

    # The image may be published after this instance boots, so retry both steps.
    for _ in $(seq 1 30); do
      if aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${local.ecr_registry}; then break; fi
      sleep 10
    done
    aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${local.ecr_registry}

    for _ in $(seq 1 30); do
      if docker pull ${local.app_image}; then break; fi
      sleep 10
    done
    docker pull ${local.app_image}

    ENV_ARGS="-e APP_ENV=${var.app_env}"
    %{if local.db_enabled~}
    # Keep the database credentials out of the xtrace output that is written
    # to /var/log/user-data.log.
    set +x

    # Retrieve and parse database credentials here.
    SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id '${var.db_secret_arn}' --region ${var.aws_region} --query SecretString --output text)
    DB_USER=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["username"])' "$SECRET_JSON")
    DB_PASSWORD=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["password"])' "$SECRET_JSON")
    ENV_ARGS="$ENV_ARGS -e DB_HOST=${var.db_host} -e DB_PORT=${var.db_port} -e DB_NAME=${var.db_name} -e DB_USER=$DB_USER -e DB_PASSWORD=$DB_PASSWORD"
    %{endif~}

    docker rm -f app-container 2>/dev/null || true
    # $ENV_ARGS holds the password, so it must not be expanded into the trace.
    set +x
    # shellcheck disable=SC2086
    docker run -d --name app-container --restart always -p 5000:5000 $ENV_ARGS ${local.app_image}
    set -x
  EOT
  )
  tag_specifications {
    resource_type = "instance"
    tags = merge(var.tags, {
      Name      = var.name
      ManagedBy = "Terraform"
      Module    = "autoscale"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(var.tags, {
      Name      = "${var.name}-root"
      ManagedBy = "Terraform"
      Module    = "autoscale"
    })
  }

  lifecycle {
    create_before_destroy = true
  }

  # Instances must not boot before they can authenticate to ECR.
  depends_on = [
    aws_iam_role_policy.ecr_read_only,
    aws_iam_role_policy_attachment.ssm_managed_instance_core,
  ]
}

# Auto Scaling Group
resource "aws_autoscaling_group" "this" {
  name                = "${var.name}-asg"
  vpc_zone_identifier = var.subnet_ids
  target_group_arns   = var.target_group_arns
  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity

  launch_template {
    id      = aws_launch_template.this.id
    version = aws_launch_template.this.latest_version
  }

  health_check_type         = "ELB"
  health_check_grace_period = 300
  default_cooldown          = 300
  wait_for_capacity_timeout = "10m"

  # Roll instances when the launch template changes instead of leaving
  # stale capacity running the previous AMI/image tag.
  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 300
    }
  }

  tag {
    key                 = "Name"
    value               = var.name
    propagate_at_launch = true
  }

  tag {
    key                 = "ManagedBy"
    value               = "Terraform"
    propagate_at_launch = true
  }

  tag {
    key                 = "Module"
    value               = "autoscale"
    propagate_at_launch = true
  }

  dynamic "tag" {
    for_each = var.tags
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Target tracking policy keeps capacity aligned with CPU load.
resource "aws_autoscaling_policy" "cpu_target_tracking" {
  count = var.cpu_alarm ? 1 : 0

  name                   = "${var.name}-cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.this.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = var.cpu_threshold
  }
}

# CloudWatch metric alarm for high CPU (notify via var.alarm_actions)
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  count               = var.cpu_alarm ? 1 : 0
  alarm_name          = "${var.name}-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_threshold
  alarm_description   = "Reports when EC2 CPU exceeds threshold"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.this.name
  }

  alarm_actions = var.alarm_actions

  tags = merge(var.tags, {
    Name      = "${var.name}-high-cpu"
    ManagedBy = "Terraform"
    Module    = "autoscale"
  })
}
