variable "app_name" {
  description = "Application name, used as the function name and resource prefix"
  type        = string
  default     = "app-four"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "bucket_name" {
  description = "Globally unique S3 bucket name receiving the uploaded objects"
  type        = string
  default     = "terraform-aws-modular-app-four-055111817997"
}

variable "table_name" {
  description = "DynamoDB table holding one item per processed object"
  type        = string
  default     = "app-four-records"
}

variable "max_receive_count" {
  description = "Deliveries before a message moves to the dead-letter queue"
  type        = number
  default     = 5

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000
    error_message = "max_receive_count must be between 1 and 1000; this stack relies on its DLQ."
  }
}

variable "log_retention_days" {
  description = "Retention of the function's log group"
  type        = number
  default     = 14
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

variable "tags" {
  description = "Common application tags"
  type        = map(string)
  default = {
    Environment = "dev"
    Project     = "terraform-aws-modular"
  }
}
