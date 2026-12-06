variable "name" {
  description = "Table name"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]{3,255}$", var.name))
    error_message = "Table names must be 3-255 alphanumeric, underscore, dot or hyphen characters."
  }
}

variable "billing_mode" {
  description = "PAY_PER_REQUEST or PROVISIONED"
  type        = string
  default     = "PAY_PER_REQUEST"

  validation {
    condition     = contains(["PAY_PER_REQUEST", "PROVISIONED"], var.billing_mode)
    error_message = "billing_mode must be PAY_PER_REQUEST or PROVISIONED."
  }
}

variable "hash_key" {
  description = "Partition key attribute name"
  type        = string

  validation {
    condition     = length(trimspace(var.hash_key)) > 0
    error_message = "hash_key cannot be empty."
  }
}

variable "hash_key_type" {
  description = "Partition key attribute type: S, N or B"
  type        = string
  default     = "S"

  validation {
    condition     = contains(["S", "N", "B"], var.hash_key_type)
    error_message = "hash_key_type must be S, N or B."
  }
}

variable "range_key" {
  description = "Optional sort key attribute name"
  type        = string
  default     = null
}

variable "range_key_type" {
  description = "Sort key attribute type: S, N or B"
  type        = string
  default     = "S"

  validation {
    condition     = contains(["S", "N", "B"], var.range_key_type)
    error_message = "range_key_type must be S, N or B."
  }
}

variable "read_capacity" {
  description = "Read capacity units; only used when billing_mode is PROVISIONED"
  type        = number
  default     = 5

  validation {
    condition     = var.read_capacity >= 1
    error_message = "read_capacity must be at least 1."
  }
}

variable "write_capacity" {
  description = "Write capacity units; only used when billing_mode is PROVISIONED"
  type        = number
  default     = 5

  validation {
    condition     = var.write_capacity >= 1
    error_message = "write_capacity must be at least 1."
  }
}

variable "point_in_time_recovery" {
  description = "Enable point-in-time recovery"
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Optional customer-managed KMS key for encryption at rest"
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws:kms:", var.kms_key_arn))
    error_message = "kms_key_arn must be null or a KMS key ARN."
  }
}

variable "ttl_attribute" {
  description = "Optional attribute holding an epoch expiry, used to expire items automatically"
  type        = string
  default     = null
}

variable "deletion_protection" {
  description = "Protect the table from deletion; must be false for the destroy workflow to succeed"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to the table"
  type        = map(string)
  default     = {}
}
