output "bucket_name" {
  description = "Bucket that triggers the pipeline when an object is uploaded"
  value       = module.s3.bucket_id
}

output "queue_url" {
  description = "Event queue URL"
  value       = module.queue.queue_url
}

output "queue_arn" {
  description = "Event queue ARN"
  value       = module.queue.queue_arn
}

output "dlq_url" {
  description = "Dead-letter queue URL receiving messages the function could not process"
  value       = module.queue.dlq_url
}

output "table_name" {
  description = "DynamoDB table holding one item per processed object"
  value       = module.table.table_name
}

output "function_name" {
  description = "Name of the consumer function"
  value       = module.handler.function_name
}

output "function_arn" {
  description = "ARN of the consumer function"
  value       = module.handler.function_arn
}

output "log_group_name" {
  description = "CloudWatch log group receiving the function's logs"
  value       = module.handler.log_group_name
}

output "alarm_topic_arn" {
  description = "SNS topic the dead-letter and function-error alarms publish to"
  value       = aws_sns_topic.alarms.arn
}

output "dlq_alarm_name" {
  description = "Alarm reporting an object waiting in the dead-letter queue"
  value       = aws_cloudwatch_metric_alarm.dlq_not_empty.alarm_name
}
