variable "name" {
  description = "Prefixo dos nomes dos recursos (project_name)"
  type        = string
}

variable "tags" {
  description = "Tags comuns aplicadas aos recursos"
  type        = map(string)
}

variable "db_name" {
  description = "Nome do banco PostgreSQL"
  type        = string
}

variable "db_username" {
  description = "Usuário master do PostgreSQL"
  type        = string
}

variable "db_password" {
  description = "Senha master do PostgreSQL. Nunca versionar: use TF_VAR_db_password"
  type        = string
  sensitive   = true
}

variable "rds_engine_version" {
  description = "Versão do PostgreSQL"
  type        = string
}

variable "rds_instance_class" {
  description = "Classe da instância RDS"
  type        = string
}

variable "rds_allocated_storage" {
  description = "Armazenamento inicial em GB (o máximo do autoscaling de storage é o dobro)"
  type        = number
}

variable "rds_backup_retention_period" {
  description = "Dias de retenção dos backups automáticos"
  type        = number
}

variable "subnet_ids" {
  description = "Subnets privadas do DB subnet group"
  type        = list(string)
}

variable "security_group_id" {
  description = "Security Group do RDS"
  type        = string
}
