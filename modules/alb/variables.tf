variable "name" {
  description = "Name of the Application Load Balancer"
  type        = string

  validation {
    condition = (
      length(var.name) >= 2 &&
      length(var.name) <= 29 &&
      can(regex("^[a-zA-Z0-9-]+$", var.name))
    )
    error_message = "ALB name must be 2-29 alphanumeric or hyphen characters (target group name adds a suffix)."
  }
}

variable "internal" {
  description = "Whether the ALB is internal"
  type        = bool
  default     = false
}

variable "enable_deletion_protection" {
  description = "Protect the ALB from accidental deletion"
  type        = bool
  default     = false
}

variable "security_group_ids" {
  description = "Security groups attached to the ALB"
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) > 0
    error_message = "At least one security group ID is required."
  }
}

variable "subnet_ids" {
  description = "Subnets where the ALB will be deployed"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "An ALB requires at least two subnets."
  }
}

variable "target_port" {
  description = "Port on which targets receive traffic"
  type        = number
  default     = 80
}

variable "health_check_path" {
  description = "Health check path"
  type        = string
  default     = "/"
}

variable "deregistration_delay" {
  description = "Seconds to wait before deregistering a target"
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags applied to ALB resources"
  type        = map(string)
  default     = {}
}

variable "vpc_id" {
  description = "VPC ID where the target group will be created"
  type        = string
}

variable "path_rules" {
  description = "Path-based routing rules for listener"
  type = list(object({
    priority         = number
    paths            = list(string)
    target_group_arn = string
  }))
  default = []

  validation {
    condition     = length(distinct([for rule in var.path_rules : rule.priority])) == length(var.path_rules)
    error_message = "Listener rule priorities must be unique."
  }
}

variable "certificate_arn" {
  description = "Validated ACM certificate ARN; supplying one adds an HTTPS listener and turns the HTTP listener into a redirect"
  type        = string
  default     = null

  validation {
    condition     = var.certificate_arn == null || can(regex("^arn:aws:acm:", var.certificate_arn))
    error_message = "certificate_arn must be null or an ACM certificate ARN."
  }
}

variable "ssl_policy" {
  description = "Predefined TLS security policy for the HTTPS listener"
  type        = string
  default     = "ELBSecurityPolicy-TLS13-1-2-2021-06"
}

variable "default_forward_to_target_group" {
  description = "Forward unmatched requests to this module's target group; otherwise return a fixed 404"
  type        = bool
  default     = true
}
