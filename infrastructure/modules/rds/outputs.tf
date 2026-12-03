output "db_instance_endpoint" {
  description = "Endpoint de conexão do RDS (host:porta)"
  value       = aws_db_instance.this.endpoint
}

output "db_instance_address" {
  description = "Hostname do RDS (sem porta) — usado como DB_HOST na aplicação"
  value       = aws_db_instance.this.address
}

output "db_instance_port" {
  description = "Porta do RDS"
  value       = aws_db_instance.this.port
}

output "db_instance_id" {
  description = "ID da instância RDS"
  value       = aws_db_instance.this.id
}

output "db_instance_arn" {
  description = "ARN da instância RDS"
  value       = aws_db_instance.this.arn
}

output "db_name" {
  description = "Nome do banco de dados criado"
  value       = aws_db_instance.this.db_name
}
