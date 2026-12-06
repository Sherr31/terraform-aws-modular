output "role_name" {
  description = "Name of the application IAM role"
  value       = aws_iam_role.this.name
}

output "role_arn" {
  description = "ARN of the application IAM role"
  value       = aws_iam_role.this.arn
}

output "role_id" {
  description = "Unique ID of the application IAM role"
  value       = aws_iam_role.this.unique_id
}

output "instance_profile_name" {
  description = "Name of the instance profile, if created"
  value       = try(aws_iam_instance_profile.this[0].name, null)
}

output "instance_profile_arn" {
  description = "ARN of the instance profile, if created"
  value       = try(aws_iam_instance_profile.this[0].arn, null)
}
