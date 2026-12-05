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

locals {
  # Supplying a domain turns on the HTTPS path: certificate, alias record, 443
  # ingress and a redirect on port 80. With no domain the stack stays HTTP-only.
  tls_enabled = var.domain_name != null
}

# VPC
module "vpc" {
  source = "../../modules/vpc"

  name                 = var.app_name
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs

  enable_nat_gateway = false

  tags = var.tags
}

# ALB Security Group
module "alb_security_group" {
  source = "../../modules/security-group"

  name        = "${var.app_name}-alb-sg"
  description = "Allow HTTP traffic to the ALB"
  vpc_id      = module.vpc.vpc_id

  # Port 443 is only opened when there is a certificate to present on it.
  ingress_rules = concat(
    [
      {
        description = "Allow HTTP traffic"
        from_port   = 80
        to_port     = 80
        protocol    = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
      }
    ],
    local.tls_enabled ? [
      {
        description = "Allow HTTPS traffic"
        from_port   = 443
        to_port     = 443
        protocol    = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
      }
    ] : []
  )

  egress_rules = [
    {
      description = "Allow outbound traffic"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  tags = var.tags
}

# EC2 Security Group
module "ec2_security_group" {
  source = "../../modules/security-group"

  name        = "${var.app_name}-ec2-sg"
  description = "Allow container traffic from the ALB only"
  vpc_id      = module.vpc.vpc_id

  # SSH is opt-in: with ssh_allowed_cidr = null (the default) no 22/tcp rule is
  # created at all and instances are reached through SSM Session Manager.
  ingress_rules = concat(
    [
      {
        description  = "Application port from the ALB"
        from_port    = 5000
        to_port      = 5000
        protocol     = "tcp"
        cidr_blocks  = []
        source_sg_id = module.alb_security_group.security_group_id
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
      description = "Allow outbound traffic"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  tags = var.tags
}

# ECR Repository (created before the instance role policy that references it)
module "ecr" {
  source = "../../modules/ecr"

  repository_name      = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  force_delete         = false

  tags = var.tags
}

# IAM role so the instance can pull from ECR and be reached via SSM
module "ec2_role" {
  source = "../../modules/iam-role"

  role_name               = "${var.app_name}-ec2-role"
  description             = "Allows the ${var.app_name} instance to pull its image from ECR"
  create_instance_profile = true

  policy_arns = [
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  ]

  inline_policies = {
    ecr-read-only = jsonencode({
      Version = "2012-10-17"
      Statement = [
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
          Resource = module.ecr.repository_arn
        }
      ]
    })
  }

  tags = var.tags
}

# EC2 Instance (runs Docker container)
module "ec2" {
  source = "../../modules/ec2"

  name               = "${var.app_name}-web-server"
  ami_id             = data.aws_ami.ubuntu.id
  instance_type      = var.instance_type
  subnet_id          = module.vpc.public_subnet_ids[0]
  security_group_ids = [module.ec2_security_group.security_group_id]
  key_name           = var.ssh_key_name

  iam_instance_profile        = module.ec2_role.instance_profile_name
  associate_public_ip_address = true


  user_data = <<-EOF
  #!/bin/bash
  set -euxo pipefail

  exec > >(tee -a /var/log/user-data.log) 2>&1

  systemctl enable --now snap.amazon-ssm-agent.amazon-ssm-agent.service || true

  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y docker.io ca-certificates curl unzip

  systemctl enable --now docker

  until docker info >/dev/null 2>&1; do
    sleep 2
  done

  # Install AWS CLI v2 separately
  ARCH=$(dpkg --print-architecture)
  case "$ARCH" in
    amd64) AWS_ARCH="x86_64" ;;
    arm64) AWS_ARCH="aarch64" ;;
    *) echo "Unsupported architecture: $ARCH"; exit 1 ;;
  esac

  curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$${AWS_ARCH}.zip" -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp
  /tmp/aws/install

  ECR_REGISTRY="${module.ecr.registry_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  APP_IMAGE="${module.ecr.repository_url}:${var.ecr_image_tag}"

  for _ in $(seq 1 30); do
    if aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin "$ECR_REGISTRY"; then break; fi
    sleep 10
  done

  aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin "$ECR_REGISTRY"

  for _ in $(seq 1 30); do
    if docker pull "$APP_IMAGE"; then break; fi
    sleep 10
  done

  docker pull "$APP_IMAGE"

  docker rm -f app-one-container 2>/dev/null || true
  docker run -d --name app-one-container --restart always \
    -p 5000:5000 -e APP_ENV=production "$APP_IMAGE"
EOF

  tags = var.tags

  depends_on = [module.ec2_role]

}

# Application Load Balancer
module "alb" {
  source = "../../modules/alb"

  name               = "${var.app_name}-alb"
  internal           = false
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = module.vpc.public_subnet_ids
  security_group_ids = [module.alb_security_group.security_group_id]

  target_port                     = 5000
  health_check_path               = "/health"
  deregistration_delay            = 30
  default_forward_to_target_group = true

  # With a certificate the ALB gains a 443 listener that owns the routing rules,
  # and port 80 only redirects to it.
  certificate_arn = one(module.acm[*].certificate_arn)

  tags = var.tags
}

# Register EC2 with the ALB Target Group
resource "aws_lb_target_group_attachment" "ec2" {
  target_group_arn = module.alb.target_group_arn
  target_id        = module.ec2.instance_id
  port             = 5000
}

# --- HTTPS: certificate, DNS record, WAF ---

module "acm" {
  source = "../../modules/acm"
  count  = local.tls_enabled ? 1 : 0

  domain_name    = var.domain_name
  hosted_zone_id = var.hosted_zone_id

  tags = var.tags
}

module "route53" {
  source = "../../modules/route53"
  count  = local.tls_enabled ? 1 : 0

  hosted_zone_id = var.hosted_zone_id
  record_name    = var.domain_name
  alb_dns_name   = module.alb.alb_dns_name
  alb_zone_id    = module.alb.alb_zone_id
}

# WAF is optional and independent of TLS: it inspects requests to the ALB either
# way. Managed rule groups are evaluated before the listener action runs.
module "waf" {
  source = "../../modules/waf"
  count  = var.enable_waf ? 1 : 0

  name         = "${var.app_name}-web-acl"
  resource_arn = module.alb.alb_arn

  tags = var.tags
}

# S3 Bucket
module "s3" {
  source = "../../modules/s3"

  bucket_name        = var.bucket_name
  versioning_enabled = true
  force_destroy      = false

  tags = var.tags
}
