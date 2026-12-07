# --- Shared VPC Reference (App One VPC) ---

# Fetch the existing app-one VPC
data "aws_vpc" "app_one_vpc" {
  filter {
    name   = "tag:Project"
    values = ["terraform-aws-modular"]
  }

  filter {
    name   = "tag:Name"
    values = ["app-one-vpc"]
  }
}

locals {
  vpc_id_suffix        = substr(data.aws_vpc.app_one_vpc.id, 4, 8)
  target_group_name    = "${var.app_name}-tg-${local.vpc_id_suffix}"
  db_subnet_group_name = "${var.db_identifier}-subnet-group-${local.vpc_id_suffix}"
}

# Fetch existing public subnets in the app-one VPC
data "aws_subnets" "app_one_public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.app_one_vpc.id]
  }

  filter {
    name   = "tag:Name"
    values = ["app-one-public-1", "app-one-public-2"]
  }
}

# Fetch existing private subnets
data "aws_subnets" "app_one_private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.app_one_vpc.id]
  }

  filter {
    name   = "tag:Name"
    values = ["app-one-private-1", "app-one-private-2"]
  }
}

# Fetch the existing shared ALB and its HTTP listener
data "aws_lb" "app_one_alb" {
  name = "app-one-alb"
}

# App One moves the shared routing rules onto the HTTPS listener once TLS is
# enabled there, so this stack follows it with alb_listener_port = 443.
data "aws_lb_listener" "shared" {
  load_balancer_arn = data.aws_lb.app_one_alb.arn
  port              = var.alb_listener_port
}

# Latest Ubuntu 24.04 AMI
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

# --- Security Groups (in app-one VPC) ---

# EC2/ASG Security Group
module "app_security_group" {
  source = "../../modules/security-group"

  name = "${var.app_name}-app-sg"
  # A security group's description cannot be changed in place, so editing this
  # string forces a destroy/create. Names must be unique per VPC, so the
  # recreate fails with InvalidGroup.Duplicate while the old group exists.
  # Keep this value identical to what is deployed.
  description = "Allow traffic from ALB to application"
  vpc_id      = data.aws_vpc.app_one_vpc.id

  # SSH is opt-in: with ssh_allowed_cidr = null (the default) no 22/tcp rule is
  # created at all and instances are reached through SSM Session Manager.
  ingress_rules = concat(
    [
      {
        description  = "Application port from the shared ALB"
        from_port    = 5000
        to_port      = 5000
        protocol     = "tcp"
        cidr_blocks  = []
        source_sg_id = tolist(data.aws_lb.app_one_alb.security_groups)[0]
      }
    ],
    var.ssh_allowed_cidr == null ? [] : [
      {
        description = "SSH access from ssh_allowed_cidr"
        from_port   = 22
        to_port     = 22
        protocol    = "tcp"
        cidr_blocks = [var.ssh_allowed_cidr]
      }
    ]
  )

  egress_rules = [
    {
      description = "Allow all outbound (ECR, SSM, RDS)"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  tags = var.tags
}

# RDS Security Group
module "rds_security_group" {
  source = "../../modules/security-group"

  name        = "${var.app_name}-rds-sg"
  description = "Database access security group"
  vpc_id      = data.aws_vpc.app_one_vpc.id

  tags = var.tags
}

# Allow PostgreSQL traffic from app-two security group
resource "aws_security_group_rule" "rds_from_app_two" {
  type                     = "ingress"
  from_port                = 5432
  to_port                  = 5432
  protocol                 = "tcp"
  security_group_id        = module.rds_security_group.security_group_id
  source_security_group_id = module.app_security_group.security_group_id
  description              = "PostgreSQL access from app-two application"
}

# --- ECR Repository ---

module "ecr" {
  source = "../../modules/ecr"

  repository_name      = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  force_delete         = false

  tags = var.tags
}

# --- Shared ALB Target Group for App Two ---

resource "aws_lb_target_group" "app_two" {
  name                 = local.target_group_name
  port                 = 5000
  protocol             = "HTTP"
  vpc_id               = data.aws_vpc.app_one_vpc.id
  target_type          = "instance"
  deregistration_delay = 30

  health_check {
    enabled             = true
    path                = "/health"
    protocol            = "HTTP"
    matcher             = "200-399"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
  }

  tags = merge(var.tags, {
    Name      = local.target_group_name
    ManagedBy = "Terraform"
    Module    = "app-two"
  })
}

# Route /app-two/* on the shared ALB to this application's target group
resource "aws_lb_listener_rule" "app_two" {
  listener_arn = data.aws_lb_listener.shared.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_two.arn
  }

  condition {
    path_pattern {
      values = ["/app-two", "/app-two/*"]
    }
  }

  tags = merge(var.tags, {
    Name      = "${var.app_name}-listener-rule"
    ManagedBy = "Terraform"
    Module    = "app-two"
  })
}

# --- Alarm Notifications ---

# The Auto Scaling group's CPU alarm had no actions, so it recorded state
# without notifying anyone. Every alarm in this stack publishes here instead.
# The email subscription is opt-in: without alarm_email the topic still exists,
# so other subscribers can be attached (or added by hand) later.
resource "aws_sns_topic" "alarms" {
  name              = "${var.app_name}-alarms"
  kms_master_key_id = "alias/aws/sns"

  tags = merge(var.tags, {
    Name      = "${var.app_name}-alarms"
    ManagedBy = "Terraform"
    Module    = "app-two"
  })
}

resource "aws_sns_topic_subscription" "alarm_email" {
  count = var.alarm_email == null ? 0 : 1

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

# --- Auto Scaling Group ---

module "autoscale" {
  source = "../../modules/autoscale"

  name               = var.app_name
  ami_id             = data.aws_ami.ubuntu.id
  instance_type      = var.instance_type
  subnet_ids         = data.aws_subnets.app_one_public.ids
  security_group_ids = [module.app_security_group.security_group_id]

  key_name                    = var.ssh_key_name
  associate_public_ip_address = true

  ecr_registry_id     = module.ecr.registry_id
  ecr_repository_arns = [module.ecr.repository_arn]
  ecr_image_url       = module.ecr.repository_url
  ecr_image_tag       = var.ecr_image_tag
  aws_region          = var.aws_region

  app_env       = "production"
  db_host       = module.rds.db_address
  db_port       = module.rds.db_port
  db_name       = module.rds.db_name
  db_secret_arn = module.rds.master_user_secret_arn

  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity
  target_group_arns   = [aws_lb_target_group.app_two.arn]
  enhanced_monitoring = true

  alarm_actions = [aws_sns_topic.alarms.arn]

  tags = var.tags
}

# --- RDS PostgreSQL ---

module "rds" {
  source = "../../modules/rds"

  identifier        = var.db_identifier
  subnet_group_name = local.db_subnet_group_name
  engine            = "postgres"
  engine_version    = "16"
  instance_class    = "db.t3.micro"

  allocated_storage     = 20
  max_allocated_storage = 100

  db_name  = var.db_name
  username = var.db_username

  subnet_ids = data.aws_subnets.app_one_private.ids

  vpc_security_group_ids = [
    module.rds_security_group.security_group_id
  ]

  backup_retention_period = 1
  publicly_accessible     = false
  storage_encrypted       = true
  deletion_protection     = var.deletion_protection

  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.db_identifier}-final"

  tags = var.tags
}

# --- S3 Bucket ---

module "s3" {
  source = "../../modules/s3"

  bucket_name        = var.bucket_name
  versioning_enabled = true
  force_destroy      = false

  tags = var.tags
}
