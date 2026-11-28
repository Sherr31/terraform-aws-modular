variable "name" {
  description = "Name prefix for Auto Scaling resources"
  type        = string

  validation {
    condition     = length(trimspace(var.name)) > 0 && length(var.name) <= 40
    error_message = "Name must not be empty and must be at most 40 characters."
  }
}

variable "ami_id" {
  description = "Optional AMI ID; defaults to latest Ubuntu 24.04"
  type        = string
  default     = null
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "subnet_ids" {
  description = "Subnet IDs for the Auto Scaling Group"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "At least 2 subnet IDs are required."
  }
}

variable "security_group_ids" {
  description = "Security group IDs for EC2 instances"
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) > 0
    error_message = "At least one security group ID is required."
  }
}

variable "key_name" {
  description = "Optional AWS EC2 SSH key pair name; leave null when using SSM Session Manager"
  type        = string
  default     = null
}

variable "associate_public_ip_address" {
  description = "Assign public IP to instances"
  type        = bool
  default     = true
}

variable "instance_profile_name" {
  description = "IAM instance profile name; auto-created if not set"
  type        = string
  default     = null
}

variable "instance_role_name" {
  description = "IAM role name for EC2 instances; auto-created if not set"
  type        = string
  default     = null
}

variable "ecr_repository_arns" {
  description = "List of ECR repository ARNs for read-only access"
  type        = list(string)
  default     = []
}

variable "ecr_registry_id" {
  description = "AWS account ID for ECR registry"
  type        = string
}

variable "ecr_image_url" {
  description = "ECR image URL (registry/repository)"
  type        = string
}

variable "ecr_image_tag" {
  description = "Immutable ECR image tag (commit SHA)"
  type        = string

  validation {
    condition     = length(trimspace(var.ecr_image_tag)) > 0 && var.ecr_image_tag != "latest"
    error_message = "Use an immutable image tag (commit SHA); the repository rejects mutable tags like 'latest'."
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "app_env" {
  description = "Application environment passed to the container as APP_ENV"
  type        = string
  default     = "production"
}

variable "db_secret_arn" {
  description = "Optional Secrets Manager ARN with database master credentials"
  type        = string
  default     = null

  validation {
    condition     = var.db_secret_arn == null || can(regex("^arn:aws:secretsmanager:", var.db_secret_arn))
    error_message = "db_secret_arn must be a valid Secrets Manager ARN or null."
  }
}

variable "db_host" {
  description = "Database hostname passed to the container as DB_HOST"
  type        = string
  default     = ""
}

variable "db_port" {
  description = "Database port passed to the container as DB_PORT"
  type        = string
  default     = "5432"
}

variable "db_name" {
  description = "Database name passed to the container as DB_NAME"
  type        = string
  default     = ""
}

variable "user_data" {
  description = "Optional custom user_data script"
  type        = string
  default     = null
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB"
  type        = number
  default     = 20

  validation {
    condition     = var.root_volume_size >= 8
    error_message = "Root volume size must be at least 8 GiB."
  }
}

variable "root_volume_type" {
  description = "Root EBS volume type"
  type        = string
  default     = "gp3"
}

variable "root_volume_encrypted" {
  description = "Encrypt root volume"
  type        = bool
  default     = true
}

variable "enhanced_monitoring" {
  description = "Enable detailed CloudWatch monitoring"
  type        = bool
  default     = true
}

variable "min_size" {
  description = "Minimum ASG capacity"
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum ASG capacity"
  type        = number
  default     = 2
}

variable "desired_capacity" {
  description = "Desired ASG capacity"
  type        = number
  default     = 1
}

variable "target_group_arns" {
  description = "ALB target group ARNs to attach instances to"
  type        = list(string)
  default     = []
}

variable "cpu_alarm" {
  description = "Create CPU target-tracking policy and alarm"
  type        = bool
  default     = true
}

variable "cpu_threshold" {
  description = "Target CPU utilization percentage for scaling and alarms"
  type        = number
  default     = 80

  validation {
    condition     = var.cpu_threshold > 0 && var.cpu_threshold <= 100
    error_message = "cpu_threshold must be between 1 and 100."
  }
}

variable "alarm_actions" {
  description = "SNS topic ARNs or other actions for alarms"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default     = {}
}
