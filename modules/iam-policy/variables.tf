variable "name" {
  description = "Name of the customer-managed IAM policy"
  type        = string

  validation {
    condition     = length(trimspace(var.name)) > 0 && length(var.name) <= 128
    error_message = "IAM policy name must be between 1 and 128 characters."
  }
}

variable "description" {
  description = "Description of the customer-managed IAM policy"
  type        = string
  default     = "Managed by Terraform"
}

variable "path" {
  description = "IAM path for the policy"
  type        = string
  default     = "/"
}

variable "policy_json" {
  description = "JSON IAM policy document"
  type        = string

  validation {
    condition     = can(jsondecode(var.policy_json)) && length(var.policy_json) <= 6144
    error_message = "policy_json must be valid JSON and no more than 6144 characters."
  }
}

variable "tags" {
  description = "Tags applied to the policy"
  type        = map(string)
  default     = {}
}
