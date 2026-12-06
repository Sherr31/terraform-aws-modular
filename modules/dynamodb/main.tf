locals {
  common_tags = merge(var.tags, {
    ManagedBy = "Terraform"
    Module    = "dynamodb"
  })

  provisioned = var.billing_mode == "PROVISIONED"
  has_range   = var.range_key != null
}

resource "aws_dynamodb_table" "this" {
  name         = var.name
  billing_mode = var.billing_mode
  hash_key     = var.hash_key
  range_key    = var.range_key

  # Capacity is only meaningful, and only accepted, in provisioned mode.
  read_capacity  = local.provisioned ? var.read_capacity : null
  write_capacity = local.provisioned ? var.write_capacity : null

  attribute {
    name = var.hash_key
    type = var.hash_key_type
  }

  dynamic "attribute" {
    for_each = local.has_range ? [var.range_key] : []

    content {
      name = attribute.value
      type = var.range_key_type
    }
  }

  point_in_time_recovery {
    enabled = var.point_in_time_recovery
  }

  # Encryption at rest is always on; a customer-managed key is optional.
  server_side_encryption {
    enabled     = true
    kms_key_arn = var.kms_key_arn
  }

  dynamic "ttl" {
    for_each = var.ttl_attribute == null ? [] : [var.ttl_attribute]

    content {
      attribute_name = ttl.value
      enabled        = true
    }
  }

  # Off by default so the destroy workflow can clean up a test stack.
  deletion_protection_enabled = var.deletion_protection

  tags = merge(local.common_tags, {
    Name = var.name
  })
}
