variable "name" {
  description = "Name of the WebACL"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,128}$", var.name))
    error_message = "Name must be 1-128 alphanumeric, hyphen or underscore characters."
  }
}

variable "resource_arn" {
  description = "ARN of the regional resource the WebACL is associated with (the ALB)"
  type        = string

  validation {
    condition     = can(regex("^arn:aws:elasticloadbalancing:", var.resource_arn))
    error_message = "WAFv2 regional scope only accepts ALB and API Gateway ARNs."
  }
}

variable "managed_rule_groups" {
  description = "AWS managed rule groups evaluated in order"
  type        = list(string)
  default = [
    "AWSManagedRulesCommonRuleSet",
    "AWSManagedRulesKnownBadInputsRuleSet",
    "AWSManagedRulesAmazonIpReputationList",
  ]

  validation {
    condition     = length(var.managed_rule_groups) > 0
    error_message = "A WebACL with no rules only adds latency; supply at least one managed rule group."
  }
}

variable "tags" {
  description = "Tags applied to the WebACL"
  type        = map(string)
  default     = {}
}
