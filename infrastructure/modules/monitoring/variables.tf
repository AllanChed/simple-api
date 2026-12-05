variable "prefix" {
  description = "Prefixo usado nos nomes dos recursos (ex: simple-api-dev)"
  type        = string
}

variable "alert_email" {
  description = "E-mail para receber notificações dos alarmes (vazio = sem subscription)"
  type        = string
  default     = ""
}

# ECS
variable "ecs_cluster_name" {
  description = "Nome do cluster ECS monitorado"
  type        = string
}

variable "ecs_service_name" {
  description = "Nome do serviço ECS monitorado"
  type        = string
}

variable "ecs_min_tasks" {
  description = "Número mínimo de tasks esperadas em execução"
  type        = number
  default     = 1
}

variable "ecs_cpu_alarm_threshold" {
  description = "Percentual de CPU do ECS que dispara o alarme"
  type        = number
  default     = 85
}

variable "ecs_memory_alarm_threshold" {
  description = "Percentual de memória do ECS que dispara o alarme"
  type        = number
  default     = 85
}

# ALB (opcional - se não houver ALB, passe null)
variable "alb_arn_suffix" {
  description = "Sufixo do ARN do ALB (formato: app/<nome>/<id>) — obtido via output do módulo alb"
  type        = string
  default     = null
}

variable "target_group_arn_suffix" {
  description = "Sufixo do ARN do Target Group — obtido via output do módulo target-group"
  type        = string
  default     = null
}

variable "alb_5xx_threshold" {
  description = "Número de erros 5xx por período que dispara o alarme"
  type        = number
  default     = 10
}

variable "alb_latency_threshold_seconds" {
  description = "Latência P95 em segundos que dispara o alarme"
  type        = number
  default     = 2
}

# RDS
variable "rds_instance_id" {
  description = "Identificador da instância RDS monitorada"
  type        = string
}

variable "rds_cpu_alarm_threshold" {
  description = "Percentual de CPU do RDS que dispara o alarme"
  type        = number
  default     = 80
}

variable "rds_connections_threshold" {
  description = "Número de conexões RDS que dispara o alarme"
  type        = number
  default     = 60
}

variable "rds_free_storage_threshold_bytes" {
  description = "Bytes livres no RDS abaixo do qual o alarme dispara (default: 2 GB)"
  type        = number
  default     = 2147483648 # 2 GB
}

# Configurações gerais dos alarmes
variable "alarm_period_seconds" {
  description = "Período de avaliação de cada alarme em segundos"
  type        = number
  default     = 300
}

variable "alarm_evaluation_periods" {
  description = "Número de períodos consecutivos para disparar o alarme"
  type        = number
  default     = 2
}

variable "tags" {
  description = "Tags aplicadas aos recursos de monitoramento"
  type        = map(string)
  default     = {}
}
