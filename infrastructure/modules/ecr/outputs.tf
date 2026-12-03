output "repository_url" {
  description = "URL completa do repositório ECR (usada no ECS task definition e na pipeline CI/CD)"
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  description = "ARN do repositório ECR (usada em políticas IAM)"
  value       = aws_ecr_repository.this.arn
}

output "repository_name" {
  description = "Nome do repositório ECR"
  value       = aws_ecr_repository.this.name
}

output "registry_id" {
  description = "ID do registry ECR (account ID)"
  value       = aws_ecr_repository.this.registry_id
}
