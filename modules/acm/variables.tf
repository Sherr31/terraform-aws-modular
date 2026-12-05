variable "domain_name" {
  description = "Domain the certificate is issued for"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.domain_name))
    error_message = "Use a lower-case fully qualified domain name, for example app.example.com."
  }
}

variable "subject_alternative_names" {
  description = "Additional names on the certificate"
  type        = list(string)
  default     = []
}

variable "hosted_zone_id" {
  description = "Route 53 zone holding the DNS validation records"
  type        = string

  validation {
    condition     = can(regex("^Z[A-Z0-9]+$", var.hosted_zone_id))
    error_message = "hosted_zone_id must be a Route 53 zone ID such as Z0123456789ABCDEFGHIJ."
  }
}

variable "tags" {
  description = "Tags applied to the certificate"
  type        = map(string)
  default     = {}
}
