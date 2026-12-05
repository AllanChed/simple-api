# output "api_url" {
#   description = "URL pública da API via ALB interno (apenas acessível via VPC)"
#   value       = "http://${module.alb.alb_dns_name}"
# }

output "api_gateway_url" {
  description = "URL pública da API via API Gateway (recomendado — otimização de custos)"
  value       = module.api_gateway.api_endpoint
}

output "ecr_repository_url" {
  description = "URL do repositório ECR — use nos comandos docker push e na pipeline"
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

output "rds_address" {
  description = "Hostname do RDS (DB_HOST)"
  value       = module.rds.db_instance_address
}

output "db_secret_arn" {
  description = "ARN do secret com as credenciais do banco"
  value       = module.db_secret.secret_arn
}

output "github_actions_role_arn" {
  description = "ARN da IAM Role OIDC — configure como AWS_ROLE_ARN nos GitHub Secrets"
  value       = module.github_oidc.role_arn
}

output "log_group_name" {
  description = "CloudWatch Log Group da aplicação"
  value       = module.ecs.log_group_name
}
