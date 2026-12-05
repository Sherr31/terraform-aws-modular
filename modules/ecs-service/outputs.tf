output "cluster_id" {
  description = "ECS cluster ID"
  value       = aws_ecs_cluster.this.id
}

output "cluster_arn" {
  description = "ECS cluster ARN"
  value       = aws_ecs_cluster.this.arn
}

output "cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.this.name
}

output "service_name" {
  description = "ECS service name"
  value       = aws_ecs_service.this.name
}

output "task_definition_arn" {
  description = "ARN of the active task definition"
  value       = aws_ecs_task_definition.this.arn
}

output "container_name" {
  description = "Container name inside the task definition"
  value       = local.container_name
}

output "log_group_name" {
  description = "CloudWatch log group receiving container logs"
  value       = aws_cloudwatch_log_group.this.name
}
