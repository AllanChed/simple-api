output "secret_arn" {
  description = "ARN do segredo com as credenciais do banco"
  value       = module.db_secret.secret_arn
}

output "db_instance_address" {
  description = "Hostname do RDS (sem porta), usado como DB_HOST"
  value       = module.rds.db_instance_address
}

output "db_instance_identifier" {
  description = "Identificador da instância RDS (dimensão DBInstanceIdentifier no CloudWatch)"
  value       = module.rds.db_instance_identifier
}
