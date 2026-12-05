variable "app_name" {
  description = "Application name"
  type        = string
  default     = "app-three"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 5000
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name"
  type        = string
  default     = "terraform-aws-modular-app-three-055111817997"
}

variable "ecr_repository_name" {
  description = "ECR repository name"
  type        = string
  default     = "app-three"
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

variable "desired_count" {
  description = "Number of Fargate tasks to run; set 0 to stop the task without destroying the service"
  type        = number
  default     = 1
}

variable "task_cpu" {
  description = "Fargate task CPU units (0.25 vCPU = 256)"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Fargate task memory in MiB"
  type        = number
  default     = 512
}

variable "tags" {
  description = "Common application tags"
  type        = map(string)
  default = {
    Environment = "dev"
    Project     = "terraform-aws-modular"
  }
}
