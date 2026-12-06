output "queue_arn" {
  description = "ARN of the main queue"
  value       = aws_sqs_queue.this.arn
}

output "queue_url" {
  description = "URL of the main queue"
  value       = aws_sqs_queue.this.id
}

output "queue_name" {
  description = "Name of the main queue"
  value       = aws_sqs_queue.this.name
}

# one() keeps these null rather than erroring when no DLQ was requested.
output "dlq_arn" {
  description = "ARN of the dead-letter queue, or null when max_receive_count is 0"
  value       = one(aws_sqs_queue.dlq[*].arn)
}

output "dlq_url" {
  description = "URL of the dead-letter queue, or null when max_receive_count is 0"
  value       = one(aws_sqs_queue.dlq[*].id)
}

# CloudWatch dimensions address a queue by name, not by URL or ARN.
output "dlq_name" {
  description = "Name of the dead-letter queue, or null when max_receive_count is 0"
  value       = one(aws_sqs_queue.dlq[*].name)
}
