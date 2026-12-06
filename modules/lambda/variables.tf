variable "name" {
  description = "Function name, also used for its role and log group"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,50}$", var.name))
    error_message = "Function names must be 1-50 alphanumeric, hyphen or underscore characters."
  }
}

variable "description" {
  description = "Function description"
  type        = string
  default     = "Managed by Terraform"
}

variable "filename" {
  description = "Path to the deployment package; ignored when image_uri is set"
  type        = string
  default     = null

  validation {
    condition     = var.filename != null || var.image_uri != null
    error_message = "Provide either a zipped filename or an image_uri."
  }
}

variable "source_code_hash" {
  description = "Base64 hash of the deployment package, so a rebuilt zip redeploys"
  type        = string
  default     = null
}

variable "handler" {
  description = "Entry point, for example handler.lambda_handler; required for zip deployments"
  type        = string
  default     = null
}

variable "runtime" {
  description = "Lambda runtime; required for zip deployments"
  type        = string
  default     = "python3.12"
}

variable "architecture" {
  description = "arm64 or x86_64"
  type        = string
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "x86_64"], var.architecture)
    error_message = "architecture must be arm64 or x86_64."
  }
}

variable "image_uri" {
  description = "Container image URI for an image deployment; replaces the zip package"
  type        = string
  default     = null
}

variable "memory_size" {
  description = "Memory in MiB, which also sets the share of CPU"
  type        = number
  default     = 256

  validation {
    condition     = var.memory_size >= 128 && var.memory_size <= 10240
    error_message = "Lambda memory must be between 128 and 10240 MiB."
  }
}

variable "timeout" {
  description = "Function timeout in seconds"
  type        = number
  default     = 30

  validation {
    condition     = var.timeout >= 1 && var.timeout <= 900
    error_message = "Lambda timeout must be between 1 and 900 seconds."
  }
}

variable "environment" {
  description = "Environment variables exposed to the function"
  type        = map(string)
  default     = {}
}

variable "kms_key_arn" {
  description = "Optional KMS key used to encrypt the function's environment variables"
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws:kms:", var.kms_key_arn))
    error_message = "kms_key_arn must be null or a KMS key ARN."
  }
}

variable "log_kms_key_arn" {
  description = "Optional KMS key used to encrypt the function's log group"
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Retention of the function's log group"
  type        = number
  default     = 14

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.log_retention_days)
    error_message = "Log retention must be a value CloudWatch Logs accepts."
  }
}

variable "reserved_concurrency" {
  description = "Reserved concurrency; -1 leaves the function on the unreserved pool"
  type        = number
  default     = -1

  validation {
    condition     = var.reserved_concurrency >= -1
    error_message = "reserved_concurrency must be -1 or greater."
  }
}

variable "tracing_mode" {
  description = "X-Ray tracing mode: PassThrough or Active"
  type        = string
  default     = "PassThrough"

  validation {
    condition     = contains(["PassThrough", "Active"], var.tracing_mode)
    error_message = "tracing_mode must be PassThrough or Active."
  }
}

variable "policy_json" {
  description = "Optional JSON policy granting the function access to the resources it uses"
  type        = string
  default     = null
}

variable "event_source_queue_arn" {
  description = "Optional SQS queue the function polls"
  type        = string
  default     = null

  validation {
    condition     = var.event_source_queue_arn == null || can(regex("^arn:aws:sqs:", var.event_source_queue_arn))
    error_message = "event_source_queue_arn must be null or an SQS queue ARN."
  }
}

variable "create_event_source_mapping" {
  description = "Create the SQS trigger. Leave null to derive it from event_source_queue_arn; set it explicitly when that ARN is only known after apply, as with a queue created in the same run."
  type        = bool
  default     = null
}

variable "event_source_enabled" {
  description = "Whether the SQS trigger is active; false deserialises nothing while the function stays deployed"
  type        = bool
  default     = true
}

variable "batch_size" {
  description = "Maximum records per invocation"
  type        = number
  default     = 10

  validation {
    condition     = var.batch_size >= 1 && var.batch_size <= 10000
    error_message = "batch_size must be between 1 and 10000."
  }
}

variable "maximum_batching_window_in_seconds" {
  description = "How long the poller waits to fill a batch"
  type        = number
  default     = 5

  validation {
    condition     = var.maximum_batching_window_in_seconds >= 0 && var.maximum_batching_window_in_seconds <= 300
    error_message = "Batching window must be between 0 and 300 seconds."
  }
}

variable "maximum_concurrency" {
  description = "Ceiling on concurrent invocations from the queue"
  type        = number
  default     = 2

  validation {
    condition     = var.maximum_concurrency >= 2 && var.maximum_concurrency <= 1000
    error_message = "maximum_concurrency must be between 2 and 1000."
  }
}

variable "tags" {
  description = "Tags applied to the function resources"
  type        = map(string)
  default     = {}
}
