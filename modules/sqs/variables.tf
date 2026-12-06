variable "name" {
  description = "Queue name"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,75}$", var.name))
    error_message = "Queue names must be 1-75 alphanumeric, hyphen or underscore characters (the -dlq suffix must fit too)."
  }
}

variable "visibility_timeout_seconds" {
  description = "How long a received message stays invisible; set it at least as long as the consumer's timeout"
  type        = number
  default     = 30

  validation {
    condition     = var.visibility_timeout_seconds >= 1 && var.visibility_timeout_seconds <= 43200
    error_message = "Visibility timeout must be between 1 and 43200 seconds."
  }
}

variable "message_retention_seconds" {
  description = "How long the queue retains a message"
  type        = number
  default     = 345600

  validation {
    condition     = var.message_retention_seconds >= 60 && var.message_retention_seconds <= 1209600
    error_message = "Message retention must be between 60 and 1209600 seconds."
  }
}

variable "receive_wait_time_seconds" {
  description = "Long-polling wait applied by ReceiveMessage"
  type        = number
  default     = 20

  validation {
    condition     = var.receive_wait_time_seconds >= 0 && var.receive_wait_time_seconds <= 20
    error_message = "Receive wait time must be between 0 and 20 seconds."
  }
}

variable "max_receive_count" {
  description = "Deliveries before a message moves to the dead-letter queue; set 0 to run without a DLQ"
  type        = number
  default     = 5

  validation {
    condition     = var.max_receive_count >= 0 && var.max_receive_count <= 1000
    error_message = "max_receive_count must be between 0 and 1000."
  }
}

variable "dlq_message_retention_seconds" {
  description = "How long the dead-letter queue retains a failed message"
  type        = number
  default     = 1209600

  validation {
    condition     = var.dlq_message_retention_seconds >= 60 && var.dlq_message_retention_seconds <= 1209600
    error_message = "Dead-letter retention must be between 60 and 1209600 seconds."
  }
}

variable "source_bucket_arn" {
  description = "Optional S3 bucket ARN allowed to send notifications to this queue"
  type        = string
  default     = null

  validation {
    condition     = var.source_bucket_arn == null || can(regex("^arn:aws:s3:::", var.source_bucket_arn))
    error_message = "source_bucket_arn must be null or an S3 bucket ARN."
  }
}

variable "create_source_policy" {
  description = "Create the S3 notification policy. Leave null to derive it from source_bucket_arn; set it explicitly when that ARN is only known after apply, as with a bucket created in the same run."
  type        = bool
  default     = null
}

variable "tags" {
  description = "Tags applied to the queues"
  type        = map(string)
  default     = {}
}
