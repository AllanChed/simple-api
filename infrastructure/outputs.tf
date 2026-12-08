output "api_gateway_url" {
  description = "URL pública da API (API Gateway HTTP API)"
  value       = module.edge.api_endpoint
}

output "ecr_repository_url" {
  description = "URL do repositório ECR — use nos comandos docker push e na pipeline"
  value       = module.compute.ecr_repository_url
}

output "ecs_cluster_name" {
  description = "Nome do cluster ECS"
  value       = module.compute.ecs_cluster_name
}

output "ecs_service_name" {
  description = "Nome do serviço ECS"
  value       = module.compute.ecs_service_name
}

output "rds_address" {
  description = "Hostname do RDS (DB_HOST)"
  value       = module.data.db_instance_address
}

output "db_secret_arn" {
  description = "ARN do secret com as credenciais do banco"
  value       = module.data.secret_arn
}

output "github_actions_role_arn" {
  description = "ARN da IAM Role OIDC — configure como AWS_ROLE_ARN nos GitHub Secrets"
  value       = module.github_oidc.role_arn
}

output "log_group_name" {
  description = "CloudWatch Log Group da aplicação"
  value       = module.compute.log_group_name
}
