# =============================================================================
# Stack de dados: credenciais do banco (Secrets Manager) e RDS PostgreSQL.
# =============================================================================

# -----------------------------------------------------------------------------
# Secrets Manager — credenciais do banco
# -----------------------------------------------------------------------------
module "db_secret" {
  source      = "../../modules/secrets-manager"
  secret_name = "/${var.name}/db"
  description = "Credenciais do PostgreSQL — ${var.name}"

  secret_string = jsonencode({
    username = var.db_username
    password = var.db_password
    dbname   = var.db_name
  })

  recovery_window_in_days = 0
  tags                    = merge(var.tags, { Name = "${var.name}-db-secret" })
}

# -----------------------------------------------------------------------------
# RDS — PostgreSQL
# -----------------------------------------------------------------------------
module "rds" {
  source = "../../modules/rds"

  identifier     = "${var.name}-postgres"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class

  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_allocated_storage * 2

  db_name     = var.db_name
  db_username = var.db_username
  db_password = var.db_password

  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_id]

  backup_retention_period = var.rds_backup_retention_period
  skip_final_snapshot     = true
  apply_immediately       = true

  tags = merge(var.tags, { Name = "${var.name}-postgres" })
}
