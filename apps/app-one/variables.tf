variable "app_name" {
  description = "Application name"
  type        = string
  default     = "app-one"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.10.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDR blocks"
  type        = list(string)
  default     = ["10.10.1.0/24", "10.10.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDR blocks"
  type        = list(string)
  default     = ["10.10.11.0/24", "10.10.12.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name"
  type        = string
  default     = "terraform-aws-modular-app-one-055111817997"
}

variable "ecr_repository_name" {
  description = "ECR repository name"
  type        = string
  default     = "app-one"
}

variable "tags" {
  description = "Common application tags"
  type        = map(string)
  default = {
    Environment = "dev"
    Project     = "terraform-aws-modular"
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "ssh_allowed_cidr" {
  description = "Optional CIDR allowed to reach the instance on port 22/tcp; leave null for no SSH ingress (SSM Session Manager only) and set it to a single trusted address when SSH is required"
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

variable "domain_name" {
  description = "Domain served over HTTPS, for example app.example.com; leave null to keep the listener HTTP-only"
  type        = string
  default     = null

  validation {
    condition     = var.domain_name == null || can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.domain_name))
    error_message = "Use a lower-case fully qualified domain name, for example app.example.com."
  }

  validation {
    condition     = (var.domain_name == null) == (var.hosted_zone_id == null)
    error_message = "domain_name and hosted_zone_id must be set together: the certificate is validated through Route 53."
  }
}

variable "hosted_zone_id" {
  description = "Route 53 zone that holds the domain and its validation records; leave null for HTTP only"
  type        = string
  default     = null

  validation {
    condition     = var.hosted_zone_id == null || can(regex("^Z[A-Z0-9]+$", var.hosted_zone_id))
    error_message = "hosted_zone_id must be a Route 53 zone ID such as Z0123456789ABCDEFGHIJ."
  }
}

variable "enable_waf" {
  description = "Attach a regional WAF WebACL with AWS managed rule groups to the ALB"
  type        = bool
  default     = false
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
