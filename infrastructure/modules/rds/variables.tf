variable "identifier" {
  description = "Identificador único da instância RDS"
  type        = string
}

variable "engine_version" {
  description = "Versão do PostgreSQL (ex: 16.3)"
  type        = string
  default     = "16.3"
}

variable "instance_class" {
  description = "Classe da instância RDS (ex: db.t4g.micro)"
  type        = string
  default     = "db.t4g.micro"
}

variable "allocated_storage" {
  description = "Armazenamento inicial alocado (GB)"
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Limite máximo para autoscaling de storage (GB). 0 = desabilitado."
  type        = number
  default     = 50
}

variable "db_name" {
  description = "Nome do banco de dados criado na instância"
  type        = string
}

variable "db_username" {
  description = "Usuário master do banco de dados"
  type        = string
}

variable "db_password" {
  description = "Senha do usuário master (injetada pelo Secrets Manager via Terraform)"
  type        = string
  sensitive   = true
}

variable "db_port" {
  description = "Porta do PostgreSQL"
  type        = number
  default     = 5432
}

variable "subnet_ids" {
  description = "Lista de subnets privadas para o DB subnet group (mínimo 2 AZs)"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups associados à instância RDS"
  type        = list(string)
}

variable "multi_az" {
  description = "Habilita Multi-AZ para alta disponibilidade (recomendado em prod)"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Dias de retenção dos backups automáticos (0 = desabilitado)"
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Habilita proteção contra deleção acidental"
  type        = bool
  default     = false
}

variable "apply_immediately" {
  description = "Aplica mudanças imediatamente em vez de aguardar a maintenance window"
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Pula o snapshot final ao destruir a instância (use true em dev)"
  type        = bool
  default     = true
}

variable "performance_insights_enabled" {
  description = "Habilita Performance Insights para monitoramento de queries"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags aplicadas aos recursos RDS"
  type        = map(string)
  default     = {}
}
