resource "aws_security_group" "this" {
  name        = var.name
  description = var.description
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = var.ingress_rules

    content {
      description     = ingress.value.description
      from_port       = ingress.value.from_port
      to_port         = ingress.value.to_port
      protocol        = ingress.value.protocol
      cidr_blocks     = ingress.value.cidr_blocks
      security_groups = try(ingress.value.source_sg_id, null) != null ? [ingress.value.source_sg_id] : []
    }
  }

  dynamic "egress" {
    for_each = var.egress_rules

    content {
      description     = egress.value.description
      from_port       = egress.value.from_port
      to_port         = egress.value.to_port
      protocol        = egress.value.protocol
      cidr_blocks     = egress.value.cidr_blocks 
      security_groups = try(egress.value.source_sg_id, null) != null ? [egress.value.source_sg_id] : []
    }
  }

  tags = merge(var.tags, {
    Name      = var.name
    ManagedBy = "Terraform"
    Module    = "security-group"
  })

  lifecycle {
    precondition {
      condition = alltrue([
        for rule in concat(var.ingress_rules, var.egress_rules) :
        length(rule.cidr_blocks) > 0 || try(rule.source_sg_id, null) != null
      ])
      error_message = "Every security group rule needs at least one CIDR block or a source security group ID."
    }

    precondition {
      condition = alltrue([
        for rule in concat(var.ingress_rules, var.egress_rules) :
        rule.protocol == "-1" || rule.from_port <= rule.to_port
      ])
      error_message = "Each rule's from_port must be less than or equal to its to_port."
    }
  }
}
