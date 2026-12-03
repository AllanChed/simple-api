# Subnet group: define em quais subnets privadas o RDS pode ser provisionado.
# Requer pelo menos 2 subnets em AZs distintas, mesmo em Single-AZ.
resource "aws_db_subnet_group" "this" {
  name        = "${var.identifier}-subnet-group"
  description = "Subnet group para RDS ${var.identifier}"
  subnet_ids  = var.subnet_ids
  tags        = var.tags
}

# Instância RDS PostgreSQL.
resource "aws_db_instance" "this" {
  identifier = var.identifier

  # Engine
  engine         = "postgres"
  # engine_version = var.engine_version
  instance_class = var.instance_class

  # Storage
  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true # criptografia em repouso obrigatória

  # Banco inicial
  db_name  = var.db_name
  username = var.db_username
  password = var.db_password
  port     = var.db_port

  # Rede e segurança
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false # nunca exposto à internet

  # Alta disponibilidade
  # Multi-AZ pode ser habilitado por variável em prod; desabilitado por padrão
  # para reduzir custo em dev/hml (~dobra o preço da instância).
  multi_az = var.multi_az

  # Backups automáticos (RPO de até 24h com retenção de 7 dias)
  backup_retention_period  = var.backup_retention_period
  backup_window            = "03:00-04:00" # UTC — fora do horário de pico
  maintenance_window       = "Mon:04:00-Mon:05:00"
  copy_tags_to_snapshot    = true
  delete_automated_backups = false

  # Proteção contra deleção acidental em produção.
  # Em dev pode ser false para facilitar o terraform destroy.
  deletion_protection = var.deletion_protection

  # Permite aplicar mudanças de configuração sem downtime imediato.
  apply_immediately = var.apply_immediately

  # Atualização automática de minor versions (patches de segurança).
  auto_minor_version_upgrade = true

  # Desabilita snapshot final ao destruir em dev (evita artefatos órfãos).
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.identifier}-final-snapshot"

  # Performance Insights — habilitar em prod para diagnóstico de queries lentas.
  performance_insights_enabled = var.performance_insights_enabled

  # Logs de auditoria para CloudWatch.
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  tags = var.tags
}
