output "function_name" {
  description = "Function name"
  value       = aws_lambda_function.this.function_name
}

output "function_arn" {
  description = "Function ARN"
  value       = aws_lambda_function.this.arn
}

output "invoke_arn" {
  description = "ARN used by API Gateway and other integrations to invoke the function"
  value       = aws_lambda_function.this.invoke_arn
}

output "role_name" {
  description = "Name of the execution role"
  value       = aws_iam_role.this.name
}

output "role_arn" {
  description = "ARN of the execution role"
  value       = aws_iam_role.this.arn
}

output "log_group_name" {
  description = "CloudWatch log group receiving the function's logs"
  value       = aws_cloudwatch_log_group.this.name
}

output "event_source_mapping_uuid" {
  description = "UUID of the SQS event source mapping, or null when the function has no trigger"
  value       = one(aws_lambda_event_source_mapping.sqs[*].uuid)
}
