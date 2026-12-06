# --- Landing bucket ---

# Objects uploaded here are the events. Nothing reads the bucket directly.
module "s3" {
  source = "../../modules/s3"

  bucket_name        = var.bucket_name
  versioning_enabled = true
  force_destroy      = false

  tags = var.tags
}

# --- Event queue ---

# A dead-letter queue is what makes a broken consumer visible: after
# max_receive_count failed deliveries the message is preserved instead of lost.
module "queue" {
  source = "../../modules/sqs"

  name                       = "${var.app_name}-events"
  visibility_timeout_seconds = 60
  max_receive_count          = var.max_receive_count

  # Grants the S3 service permission to deliver notifications to this queue,
  # scoped to this one bucket. The bucket is created in this same apply, so its
  # ARN is unknown at plan time and the policy cannot be counted from it.
  source_bucket_arn    = module.s3.bucket_arn
  create_source_policy = true

  tags = var.tags
}

# --- Record store ---

module "table" {
  source = "../../modules/dynamodb"

  name                = var.table_name
  hash_key            = "id"
  billing_mode        = "PAY_PER_REQUEST"
  deletion_protection = false

  tags = var.tags
}

# --- Handler ---

# Built from src/ at plan time: no Docker daemon, no image registry, and the
# source_code_hash makes a code change replace the function.
data "archive_file" "handler" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.module}/build/handler.zip"
}

module "handler" {
  source = "../../modules/lambda"

  name             = var.app_name
  description      = "Writes one DynamoDB item per object delivered by the bucket's SQS queue"
  filename         = data.archive_file.handler.output_path
  source_code_hash = data.archive_file.handler.output_base64sha256
  handler          = "handler.lambda_handler"
  runtime          = "python3.12"

  memory_size = 256
  timeout     = 30

  environment = {
    APP_ENV    = "production"
    TABLE_NAME = module.table.table_name
  }

  # Only what this function uses: write the table, read the bucket, and consume
  # from the one queue.
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteRecords"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = module.table.table_arn
      },
      {
        Sid      = "ReadLandingObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = "${module.s3.bucket_arn}/*"
      },
      {
        Sid    = "ConsumeQueue"
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = module.queue.queue_arn
      }
    ]
  })

  # The queue is created in this same apply, so its ARN is unknown at plan time
  # and the trigger cannot be counted from it.
  event_source_queue_arn      = module.queue.queue_arn
  create_event_source_mapping = true
  batch_size                  = 10
  maximum_concurrency         = 2

  log_retention_days = var.log_retention_days

  tags = var.tags
}

# --- Wiring ---

# S3 can only publish to a queue whose policy allows it, so this waits for the
# queue and its policy to exist.
resource "aws_s3_bucket_notification" "this" {
  bucket = module.s3.bucket_id

  queue {
    id        = "object-created"
    queue_arn = module.queue.queue_arn
    events    = ["s3:ObjectCreated:*"]
  }

  depends_on = [module.queue]
}

# --- Alarms ---

# A dead-letter queue only preserves a failure; nothing looks at it unless an
# alarm points there. Both alarms publish to this one topic. The email
# subscription is opt-in: without alarm_email the topic still exists, so other
# subscribers can be attached to alarm_topic_arn later.
resource "aws_sns_topic" "alarms" {
  name              = "${var.app_name}-alarms"
  kms_master_key_id = "alias/aws/sns"

  tags = merge(var.tags, {
    Name      = "${var.app_name}-alarms"
    ManagedBy = "Terraform"
    Module    = "app-four"
  })
}

resource "aws_sns_topic_subscription" "alarm_email" {
  count = var.alarm_email == null ? 0 : 1

  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

# Fires as soon as anything reaches the dead-letter queue, which means an object
# failed every retry the redrive policy allows.
resource "aws_cloudwatch_metric_alarm" "dlq_not_empty" {
  alarm_name        = "${var.app_name}-dlq-not-empty"
  alarm_description = "Objects exhausted their retries and are waiting in ${var.app_name}-events-dlq"

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"
  dimensions = {
    QueueName = module.queue.dlq_name
  }

  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  # An empty queue publishes no datapoint; that is healthy, not missing data.
  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alarms.arn]

  tags = merge(var.tags, {
    Name      = "${var.app_name}-dlq-not-empty"
    ManagedBy = "Terraform"
    Module    = "app-four"
  })
}

# Every invocation that throws is retried by SQS, so this alarm reports retries
# that may still succeed. The DLQ alarm above reports the ones that did not.
resource "aws_cloudwatch_metric_alarm" "function_errors" {
  alarm_name        = "${var.app_name}-errors"
  alarm_description = "${var.app_name} failed an invocation; the queue will retry it"

  namespace   = "AWS/Lambda"
  metric_name = "Errors"
  dimensions = {
    FunctionName = module.handler.function_name
  }

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alarms.arn]

  tags = merge(var.tags, {
    Name      = "${var.app_name}-errors"
    ManagedBy = "Terraform"
    Module    = "app-four"
  })
}
