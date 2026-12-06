locals {
  common_tags = merge(var.tags, {
    ManagedBy = "Terraform"
    Module    = "lambda"
  })

  # Exactly one deployment artifact: a zipped package or a container image.
  is_image = var.image_uri != null
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-role"
  description        = "Execution role for the ${var.name} function"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = merge(local.common_tags, {
    Name = "${var.name}-role"
  })
}

# Write to CloudWatch Logs; every function needs it and nothing wider.
resource "aws_iam_role_policy_attachment" "basic_execution" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# The function's own permissions are a variable, so the caller states exactly
# which table, queue or bucket it may touch.
resource "aws_iam_role_policy" "inline" {
  count = var.policy_json == null ? 0 : 1

  name   = "${var.name}-policy"
  role   = aws_iam_role.this.id
  policy = var.policy_json
}

# Created explicitly so retention is bounded and the function does not create an
# unmanaged log group on first invocation.
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_kms_key_arn

  tags = local.common_tags
}

resource "aws_lambda_function" "this" {
  function_name = var.name
  description   = var.description
  role          = aws_iam_role.this.arn

  package_type  = local.is_image ? "Image" : "Zip"
  image_uri     = var.image_uri
  filename      = local.is_image ? null : var.filename
  handler       = local.is_image ? null : var.handler
  runtime       = local.is_image ? null : var.runtime
  architectures = [var.architecture]

  # Only meaningful for a zip deployment, so it is null for images.
  source_code_hash = local.is_image ? null : var.source_code_hash

  memory_size                    = var.memory_size
  timeout                        = var.timeout
  reserved_concurrent_executions = var.reserved_concurrency

  # Encrypts the environment variables at rest with a key the caller controls.
  kms_key_arn = var.kms_key_arn

  environment {
    variables = var.environment
  }

  tracing_config {
    mode = var.tracing_mode
  }

  depends_on = [
    aws_cloudwatch_log_group.this,
    aws_iam_role_policy_attachment.basic_execution,
    aws_iam_role_policy.inline,
  ]

  tags = merge(local.common_tags, {
    Name = var.name
  })
}

# Polls the queue and invokes the function in batches. Failed batches are
# retried, and the queue's own redrive policy moves them to its DLQ.
resource "aws_lambda_event_source_mapping" "sqs" {
  # Same reason as the SQS policy: a queue created in the same apply has no ARN
  # at plan time, so the trigger needs an explicit flag rather than a null test.
  count = var.create_event_source_mapping == null ? (var.event_source_queue_arn == null ? 0 : 1) : (var.create_event_source_mapping ? 1 : 0)

  event_source_arn                   = var.event_source_queue_arn
  function_name                      = aws_lambda_function.this.arn
  batch_size                         = var.batch_size
  maximum_batching_window_in_seconds = var.maximum_batching_window_in_seconds
  enabled                            = var.event_source_enabled

  scaling_config {
    maximum_concurrency = var.maximum_concurrency
  }

  depends_on = [aws_iam_role_policy.inline]
}
