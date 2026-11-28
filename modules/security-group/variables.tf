
variable "name" {
  description = "Name of the security group"
  type        = string

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "Security group name cannot be empty."
  }
}

variable "description" {
  # AWS has no API to modify a security group's description, so the provider
  # treats this as ForceNew. Changing it on an existing group destroys and
  # recreates the group, and because names are unique per VPC the recreate
  # fails while the original still exists. Do not reword it casually.
  description = "Description of the security group (changing this replaces the group)"
  type        = string
  default     = "Managed by Terraform"
}

variable "vpc_id" {
  description = "ID of the VPC where the security group will be created"
  type        = string
}

variable "ingress_rules" {
  description = "Inbound security group rules"

  type = list(object({
    description  = optional(string)
    from_port    = number
    to_port      = number
    protocol     = string
    cidr_blocks  = optional(list(string), [])
    source_sg_id = optional(string)
  }))

  default = []
}

variable "egress_rules" {
  description = "Outbound security group rules"

  type = list(object({
    description  = optional(string)
    from_port    = number
    to_port      = number
    protocol     = string
    cidr_blocks  = optional(list(string), ["0.0.0.0/0"])
    source_sg_id = optional(string)
  }))

  default = []
}

variable "tags" {
  description = "Tags applied to the security group"
  type        = map(string)
  default     = {}
}
