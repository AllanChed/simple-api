variable "namespace_name" {
  description = "Nome do namespace privado (ex: local)"
  type        = string
}

variable "service_name" {
  description = "Nome do serviço no Cloud Map"
  type        = string
}

variable "vpc_id" {
  description = "ID da VPC"
  type        = string
}

variable "dns_ttl" {
  description = "TTL dos registros DNS em segundos"
  type        = number
  default     = 10
}

variable "health_check_custom_config_failure_threshold" {
  description = "Número de falhas consecutivas antes de marcar como unhealthy"
  type        = number
  default     = 1
}

variable "tags" {
  description = "Tags aplicadas aos recursos"
  type        = map(string)
  default     = {}
}
