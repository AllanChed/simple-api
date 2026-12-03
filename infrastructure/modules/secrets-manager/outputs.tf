output "secret_arn" {
  description = "ARN do secret (usado em políticas IAM e no ECS task definition)"
  value       = aws_secretsmanager_secret.this.arn
}

output "secret_name" {
  description = "Nome do secret"
  value       = aws_secretsmanager_secret.this.name
}

output "secret_version_id" {
  description = "ID da versão atual do secret"
  value       = aws_secretsmanager_secret_version.this.version_id
}
