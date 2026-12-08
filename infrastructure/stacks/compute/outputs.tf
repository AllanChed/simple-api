output "ecr_repository_name" {
  description = "Nome do repositório ECR"
  value       = module.ecr.repository_name
}

output "ecr_repository_url" {
  description = "URL do repositório ECR"
  value       = module.ecr.repository_url
}

output "ecs_cluster_name" {
  description = "Nome do cluster ECS"
  value       = module.ecs.cluster_name
}

output "ecs_service_name" {
  description = "Nome do serviço ECS"
  value       = module.ecs.service_name
}

output "log_group_name" {
  description = "Log group CloudWatch da aplicação"
  value       = module.ecs.log_group_name
}

output "service_discovery_arn" {
  description = "ARN do serviço do Cloud Map (alvo do API Gateway)"
  value       = module.service_discovery.service_discovery_arn
}
