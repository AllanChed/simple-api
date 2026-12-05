variable "prefix" {
  description = "Prefixo usado nos nomes dos recursos (ex: simple-api)"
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

variable "container_insights_enabled" {
  description = "Informe true somente se o Container Insights estiver ligado no cluster. Habilita o alarme de RunningTaskCount, que depende dessa métrica."
  type        = bool
  default     = false
}

# API Gateway
variable "api_gateway_id" {
  description = "ID do HTTP API monitorado (null = sem alarme de 5xx do API Gateway)"
  type        = string
  default     = null
}

variable "apigw_5xx_threshold" {
  description = "Número de respostas 5xx por minuto acima do qual o alarme dispara"
  type        = number
  default     = 5
}

variable "apigw_5xx_evaluation_periods" {
  description = "Número de minutos consecutivos acima do limite para disparar o alarme de 5xx"
  type        = number
  default     = 2
}

# RDS
variable "rds_instance_identifier" {
  description = "IDENTIFICADOR da instância RDS (ex: simple-api-postgres), usado na dimensão DBInstanceIdentifier. Não use o ID de recurso (db-XXXX)."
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
