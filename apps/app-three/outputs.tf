output "alb_dns_name" {
  description = "Shared Application Load Balancer DNS name"
  value       = data.aws_lb.app_one_alb.dns_name
}

output "app_url" {
  description = "Base URL the deploy smoke test probes"
  value       = coalesce(var.public_url, "http://${data.aws_lb.app_one_alb.dns_name}")
}

output "target_group_arn" {
  description = "Target group receiving the Fargate task ENIs"
  value       = aws_lb_target_group.app_three.arn
}

output "listener_rule_arn" {
  description = "Shared ALB listener rule routing /app-three/*"
  value       = aws_lb_listener_rule.app_three.arn
}

output "ecs_cluster_name" {
  description = "ECS cluster running the service"
  value       = module.ecs_service.cluster_name
}

output "ecs_service_name" {
  description = "ECS service name"
  value       = module.ecs_service.service_name
}

output "task_definition_arn" {
  description = "Active task definition ARN"
  value       = module.ecs_service.task_definition_arn
}

output "log_group_name" {
  description = "CloudWatch log group for the container"
  value       = module.ecs_service.log_group_name
}

output "ecr_repository_url" {
  description = "ECR Docker repository URL"
  value       = module.ecr.repository_url
}

output "security_group_id" {
  description = "Security group attached to the task ENIs"
  value       = module.app_security_group.security_group_id
}
