variable "app_name" {
  description = "Application name"
  type        = string
  default     = "app-two"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name"
  type        = string
  default     = "terraform-aws-modular-app-two-055111817997"
}

variable "ecr_repository_name" {
  description = "ECR repository name"
  type        = string
  default     = "app-two"
}

variable "ecr_image_tag" {
  description = "Immutable ECR image tag to deploy (commit SHA published by docker-publish.yml)"
  type        = string
  default     = "02f727c4e297fe1d68dba8feb9539e30cacec871"

  validation {
    condition     = length(trimspace(var.ecr_image_tag)) > 0 && var.ecr_image_tag != "latest"
    error_message = "Use an immutable image tag (commit SHA); the repository rejects mutable tags like 'latest'."
  }
}

variable "ssh_allowed_cidr" {
  description = "Optional CIDR allowed to reach Auto Scaling instances on port 22/tcp; leave null for no SSH ingress (SSM Session Manager only) and set it to a single trusted address when SSH is required"
  type        = string
  default     = null

  validation {
    condition     = var.ssh_allowed_cidr == null || can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "ssh_allowed_cidr must be null or a valid IPv4 CIDR block."
  }

  validation {
    condition     = var.ssh_allowed_cidr != "0.0.0.0/0"
    error_message = "Refusing to open port 22/tcp to every address; use SSM Session Manager or a specific CIDR."
  }
}

variable "ssh_key_name" {
  description = "Existing EC2 key pair name for SSH access; leave null to rely on SSM Session Manager only"
  type        = string
  default     = null
}

variable "alb_listener_port" {
  description = "Port of the shared ALB listener that carries the path rules (443 once App One has TLS)"
  type        = number
  default     = 80

  validation {
    condition     = contains([80, 443], var.alb_listener_port)
    error_message = "The shared ALB only listens on 80 or 443."
  }
}

variable "public_url" {
  description = "Base URL this application is reached at, used by the deploy smoke test; defaults to the ALB DNS name over HTTP"
  type        = string
  default     = null

  validation {
    condition     = var.public_url == null || can(regex("^https?://", var.public_url))
    error_message = "public_url must start with http:// or https://."
  }
}

variable "alarm_email" {
  description = "Optional address subscribed to the alarm topic; leave null to create the topic without an email subscriber"
  type        = string
  default     = null

  validation {
    condition     = var.alarm_email == null || can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alarm_email))
    error_message = "alarm_email must be null or a valid email address."
  }
}

variable "min_size" {
  description = "Minimum Auto Scaling Group capacity"
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum Auto Scaling Group capacity"
  type        = number
  default     = 2
}

variable "desired_capacity" {
  description = "Desired Auto Scaling Group capacity"
  type        = number
  default     = 1
}

variable "db_identifier" {
  description = "RDS database identifier"
  type        = string
  default     = "app-two-postgres"
}

variable "db_name" {
  description = "Database name"
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "Database master username"
  type        = string
  default     = "dbadmin"
}

variable "deletion_protection" {
  description = "Protect the database from deletion; must be false for the destroy workflow to succeed"
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Skip the final snapshot on destroy; keeps repeat create/destroy cycles working"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Common application tags"
  type        = map(string)
  default = {
    Environment = "dev"
    Project     = "terraform-aws-modular"
  }
}
