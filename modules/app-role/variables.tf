variable "role_name" {
  description = "Name of the application IAM role"
  type        = string

  validation {
    condition     = length(trimspace(var.role_name)) > 0 && length(var.role_name) <= 64
    error_message = "IAM role name must be between 1 and 64 characters."
  }
}

variable "description" {
  description = "Description of the application IAM role"
  type        = string
  default     = "Application runtime role managed by Terraform"
}

variable "path" {
  description = "IAM path for the role and optional instance profile"
  type        = string
  default     = "/"
}

variable "trusted_service_principals" {
  description = "AWS service principals allowed to assume this role"
  type        = list(string)
  default     = ["ec2.amazonaws.com"]

  validation {
    condition = (
      length(var.trusted_service_principals) > 0 &&
      alltrue([for principal in var.trusted_service_principals : length(trimspace(principal)) > 0])
    )
    error_message = "At least one non-empty trusted service principal is required."
  }
}

variable "policy_arns" {
  description = "Managed policy ARNs to attach to the application role; values must be known during planning"
  type        = list(string)
  default     = []
}

variable "named_policy_arns" {
  description = "Map of stable attachment keys to managed policy ARNs; ARNs may be unknown until apply"
  type        = map(string)
  default     = {}
}

variable "permissions_boundary_arn" {
  description = "Optional permissions boundary ARN"
  type        = string
  default     = null
}

variable "create_instance_profile" {
  description = "Whether to create an EC2 instance profile for the role"
  type        = bool
  default     = false
}

variable "instance_profile_name" {
  description = "Optional instance profile name; defaults to the role name"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to the role and optional instance profile"
  type        = map(string)
  default     = {}
}
