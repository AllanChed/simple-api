output "execution_role_arn" {
  description = "ARN da execution role do ECS"
  value       = module.ecs_execution_role.role_arn
}

output "execution_role_name" {
  description = "Nome da execution role do ECS"
  value       = module.ecs_execution_role.role_name
}

output "task_role_arn" {
  description = "ARN da task role da aplicação"
  value       = module.ecs_task_role.role_arn
}

output "task_role_name" {
  description = "Nome da task role da aplicação"
  value       = module.ecs_task_role.role_name
}
