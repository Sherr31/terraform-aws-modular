resource "aws_lb" "this" {
  name               = var.name
  internal           = var.internal
  load_balancer_type = "application"
  security_groups    = var.security_group_ids
  subnets            = var.subnet_ids

  enable_deletion_protection = var.enable_deletion_protection

  tags = merge(var.tags, {
    Name      = var.name
    ManagedBy = "Terraform"
    Module    = "alb"
  })
}

resource "aws_lb_target_group" "this" {
  # Target group names must be unique per account/region, and port/protocol/
  # vpc_id changes force a replacement. A fixed name makes that replacement
  # fail with DuplicateTargetGroupName while the old group still exists, so the
  # name includes a hash of those immutable inputs: the new group gets a new
  # name, the listener moves to it, then the old group is deleted.
  # (name_prefix is capped at 6 characters for target groups, so it can't be
  # used for a readable name.) Total length stays within the 32 char limit.
  name                 = "${substr(var.name, 0, 21)}-${substr(md5("${var.target_port}-${var.vpc_id}"), 0, 6)}-tg"
  port                 = var.target_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "instance"
  deregistration_delay = var.deregistration_delay

  health_check {
    enabled             = true
    path                = var.health_check_path
    protocol            = "HTTP"
    matcher             = "200-399"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
  }

  tags = merge(var.tags, {
    Name      = "${var.name}-tg"
    ManagedBy = "Terraform"
    Module    = "alb"
  })

  # The listener points at this group, so the replacement must be able to
  # create the new group, move the listener, then delete the old group.
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = var.default_forward_to_target_group ? "forward" : "fixed-response"
    target_group_arn = var.default_forward_to_target_group ? aws_lb_target_group.this.arn : null

    dynamic "fixed_response" {
      for_each = var.default_forward_to_target_group ? [] : [1]

      content {
        content_type = "text/plain"
        message_body = "Not Found"
        status_code  = "404"
      }
    }
  }

  tags = merge(var.tags, {
    Name      = "${var.name}-http-listener"
    ManagedBy = "Terraform"
    Module    = "alb"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# Path-based routing rules for additional applications sharing this ALB
resource "aws_lb_listener_rule" "path_rules" {
  for_each = { for idx, rule in var.path_rules : idx => rule }

  listener_arn = aws_lb_listener.http.arn
  priority     = each.value.priority

  action {
    type             = "forward"
    target_group_arn = each.value.target_group_arn
  }

  condition {
    path_pattern {
      values = each.value.paths
    }
  }

  tags = merge(var.tags, {
    Name      = "${var.name}-rule-${each.key}"
    ManagedBy = "Terraform"
    Module    = "alb"
  })
}
