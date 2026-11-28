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
  default     = "e2641a85768e7a954467d7def53be9e4145ddeed"

  validation {
    condition     = length(trimspace(var.ecr_image_tag)) > 0 && var.ecr_image_tag != "latest"
    error_message = "Use an immutable image tag (commit SHA); the repository rejects mutable tags like 'latest'."
  }
}

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to reach Auto Scaling instances on port 22/tcp; restrict this to your own IP in shared accounts"
  type        = string
  default     = "0.0.0.0/0"

  validation {
    condition     = can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "ssh_allowed_cidr must be a valid IPv4 CIDR block."
  }
}

variable "ssh_key_name" {
  description = "Existing EC2 key pair name for SSH access; leave null to rely on SSM Session Manager only"
  type        = string
  default     = null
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
