variable "hosted_zone_id" {
  description = "Route 53 zone that holds the record"
  type        = string

  validation {
    condition     = can(regex("^Z[A-Z0-9]+$", var.hosted_zone_id))
    error_message = "hosted_zone_id must be a Route 53 zone ID such as Z0123456789ABCDEFGHIJ."
  }
}

variable "record_name" {
  description = "Fully qualified name to create, for example app.example.com"
  type        = string

  validation {
    condition     = length(trimspace(var.record_name)) > 0
    error_message = "record_name cannot be empty."
  }
}

variable "alb_dns_name" {
  description = "DNS name of the load balancer the record points at"
  type        = string
}

variable "alb_zone_id" {
  description = "Canonical hosted zone ID of the load balancer"
  type        = string
}
