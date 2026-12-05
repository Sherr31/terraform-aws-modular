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

# Fargate tasks are placed in the public subnets: App One deliberately has no
# NAT gateway, so a task ENI needs a public IP to reach ECR and CloudWatch Logs.
# Inbound traffic is still restricted to the shared ALB's security group.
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

# --- Security Group (in app-one VPC) ---

module "app_security_group" {
  source = "../../modules/security-group"

  name = "${var.app_name}-tasks-sg"
  # A security group's description cannot be changed in place, so editing this
  # string forces a destroy/create. Names must be unique per VPC, so the
  # recreate fails with InvalidGroup.Duplicate while the old group exists.
  # Keep this value identical to what is deployed.
  description = "Allow traffic from the shared ALB to Fargate tasks"
  vpc_id      = data.aws_vpc.app_one_vpc.id

  ingress_rules = [
    {
      description  = "Application port from the shared ALB"
      from_port    = var.container_port
      to_port      = var.container_port
      protocol     = "tcp"
      cidr_blocks  = []
      source_sg_id = tolist(data.aws_lb.app_one_alb.security_groups)[0]
    }
  ]

  egress_rules = [
    {
      description = "Allow all outbound (ECR, CloudWatch Logs)"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  tags = var.tags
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

# --- Task Execution Role ---

# Fargate pulls the image and writes container logs with the execution role.
# The application itself needs no AWS API permissions, so no task role is created.
module "task_execution_role" {
  source = "../../modules/iam-role"

  role_name      = "${var.app_name}-task-execution-role"
  description    = "Allows the ${var.app_name} Fargate task to pull its image from ECR and write logs"
  trusted_entity = "ecs-tasks.amazonaws.com"

  policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
  ]

  tags = var.tags
}

# --- Shared ALB Target Group for App Three ---

# target_type "ip" registers the Fargate task ENIs rather than instances.
resource "aws_lb_target_group" "app_three" {
  name                 = "${var.app_name}-tg"
  port                 = var.container_port
  protocol             = "HTTP"
  vpc_id               = data.aws_vpc.app_one_vpc.id
  target_type          = "ip"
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
    Name      = "${var.app_name}-tg"
    ManagedBy = "Terraform"
    Module    = "app-three"
  })
}

# Route /app-three/* on the shared ALB to this application's target group
resource "aws_lb_listener_rule" "app_three" {
  listener_arn = data.aws_lb_listener.shared.arn
  priority     = 30

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_three.arn
  }

  condition {
    path_pattern {
      values = ["/app-three", "/app-three/*"]
    }
  }

  tags = merge(var.tags, {
    Name      = "${var.app_name}-listener-rule"
    ManagedBy = "Terraform"
    Module    = "app-three"
  })
}

# --- ECS Fargate Service ---

module "ecs_service" {
  source = "../../modules/ecs-service"

  name            = var.app_name
  container_image = "${module.ecr.repository_url}:${var.ecr_image_tag}"
  container_port  = var.container_port

  environment = {
    APP_ENV = "production"
  }

  execution_role_arn = module.task_execution_role.role_arn
  subnet_ids         = data.aws_subnets.app_one_public.ids
  security_group_ids = [module.app_security_group.security_group_id]
  assign_public_ip   = true

  task_cpu         = var.task_cpu
  task_memory      = var.task_memory
  desired_count    = var.desired_count
  target_group_arn = aws_lb_target_group.app_three.arn

  tags = var.tags

  # The task definition references the role, but not its policy attachment, so
  # wait for the whole module before the task tries to pull from ECR.
  depends_on = [module.task_execution_role]
}
