output "role_name" {
  description = "Name of the IAM role"
  value       = aws_iam_role.this.name
}

output "role_arn" {
  description = "ARN of the IAM role"
  value       = aws_iam_role.this.arn
}

output "role_id" {
  description = "Unique ID of the IAM role"
  value       = aws_iam_role.this.unique_id
}

output "assume_role_policy" {
  description = "Trust policy of the IAM role"
  value       = aws_iam_role.this.assume_role_policy
}

output "instance_profile_name" {
  description = "Name of the instance profile, if created"
  value       = try(aws_iam_instance_profile.this[0].name, null)
}
