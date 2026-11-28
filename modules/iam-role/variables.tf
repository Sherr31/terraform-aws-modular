variable "role_name" {
  description = "Name of the IAM role"
  type        = string

  validation {
    condition     = length(trimspace(var.role_name)) > 0
    error_message = "IAM role name cannot be empty."
  }
}

variable "description" {
  description = "Description of the IAM role"
  type        = string
  default     = "Managed by Terraform"
}

variable "trusted_entity" {
  description = "AWS service allowed to assume this role"
  type        = string
  default     = "ec2.amazonaws.com"
}

variable "policy_arns" {
  description = "List of managed IAM policy ARNs to attach"
  type        = list(string)
  default     = []
}

variable "inline_policies" {
  description = "Map of inline policy name to JSON policy document"
  type        = map(string)
  default     = {}
}

variable "create_instance_profile" {
  description = "Create an EC2 instance profile for this role"
  type        = bool
  default     = false
}

variable "instance_profile_name" {
  description = "Instance profile name; defaults to the role name"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to the IAM role"
  type        = map(string)
  default     = {}
}
