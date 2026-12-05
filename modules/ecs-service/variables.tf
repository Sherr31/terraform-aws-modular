variable "name" {
  description = "Service, cluster and task family name prefix"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9-]{1,32}$", var.name))
    error_message = "Name must be 1-32 alphanumeric or hyphen characters."
  }
}

variable "container_image" {
  description = "Full image reference, including the immutable tag"
  type        = string

  validation {
    condition     = length(trimspace(var.container_image)) > 0
    error_message = "container_image cannot be empty."
  }
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 5000
}

variable "task_cpu" {
  description = "Fargate task CPU units (0.25 vCPU = 256)"
  type        = number
  default     = 256

  validation {
    condition     = contains([256, 512, 1024, 2048, 4096], var.task_cpu)
    error_message = "Fargate accepts CPU values 256, 512, 1024, 2048 or 4096."
  }
}

variable "task_memory" {
  description = "Fargate task memory in MiB"
  type        = number
  default     = 512

  validation {
    condition     = var.task_memory >= 512 && var.task_memory <= 30720
    error_message = "Fargate requires between 512 and 30720 MiB of memory."
  }
}

variable "environment" {
  description = "Non-secret environment variables passed to the container"
  type        = map(string)
  default     = {}
}

variable "execution_role_arn" {
  description = "Task execution role used to pull the image and write logs"
  type        = string
}

variable "task_role_arn" {
  description = "Optional task role granting the container AWS API permissions"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "Subnets the tasks are placed in"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) > 0
    error_message = "At least one subnet ID is required."
  }
}

variable "security_group_ids" {
  description = "Security groups attached to the task ENIs"
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) > 0
    error_message = "At least one security group ID is required."
  }
}

variable "assign_public_ip" {
  description = "Give the task a public IP so it can reach ECR without a NAT gateway"
  type        = bool
  default     = false
}

variable "target_group_arn" {
  description = "Target group the service registers itself with; leave null for a service with no load balancer"
  type        = string
  default     = null
}

variable "desired_count" {
  description = "Number of running tasks"
  type        = number
  default     = 1

  validation {
    condition     = var.desired_count >= 0
    error_message = "desired_count cannot be negative."
  }
}

variable "container_insights" {
  description = "Enable CloudWatch Container Insights on the cluster"
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Retention of the container log group"
  type        = number
  default     = 14
}

variable "tags" {
  description = "Tags applied to the ECS resources"
  type        = map(string)
  default     = {}
}
