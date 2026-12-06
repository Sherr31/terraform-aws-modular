locals {
  common_tags = merge(var.tags, {
    ManagedBy = "Terraform"
    Module    = "sqs"
  })

  # max_receive_count = 0 is the documented way to run without a DLQ.
  create_dlq = var.max_receive_count > 0
}

# Messages that fail max_receive_count times land here instead of being dropped,
# so a broken consumer is visible rather than silent.
resource "aws_sqs_queue" "dlq" {
  count = local.create_dlq ? 1 : 0

  name                      = "${var.name}-dlq"
  message_retention_seconds = var.dlq_message_retention_seconds
  sqs_managed_sse_enabled   = true

  tags = merge(local.common_tags, {
    Name = "${var.name}-dlq"
  })
}

resource "aws_sqs_queue" "this" {
  name                       = var.name
  visibility_timeout_seconds = var.visibility_timeout_seconds
  message_retention_seconds  = var.message_retention_seconds
  receive_wait_time_seconds  = var.receive_wait_time_seconds
  sqs_managed_sse_enabled    = true

  # redrive_policy is only valid when a dead-letter queue is actually created.
  redrive_policy = local.create_dlq ? jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq[0].arn
    maxReceiveCount     = var.max_receive_count
  }) : null

  tags = merge(local.common_tags, {
    Name = "${var.name}"
  })
}

# S3 can only deliver notifications to a queue whose policy allows the S3
# service to write to it, scoped to the one bucket that produces the events.
#
# The count is written out rather than left to source_bucket_arn because a
# bucket created in the same apply has no ARN at plan time, and count must be
# known then. create_source_policy states the intent explicitly; null keeps the
# original derive-from-the-ARN behaviour.
data "aws_iam_policy_document" "source" {
  count = var.create_source_policy == null ? (var.source_bucket_arn == null ? 0 : 1) : (var.create_source_policy ? 1 : 0)

  statement {
    sid    = "AllowBucketNotifications"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["s3.amazonaws.com"]
    }

    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.this.arn]

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [var.source_bucket_arn]
    }
  }
}

resource "aws_sqs_queue_policy" "source" {
  count = var.create_source_policy == null ? (var.source_bucket_arn == null ? 0 : 1) : (var.create_source_policy ? 1 : 0)

  queue_url = aws_sqs_queue.this.id
  policy    = data.aws_iam_policy_document.source[0].json
}
