variable "api_name" {
  description = "Nome do API Gateway"
  type        = string
}

variable "description" {
  description = "Descrição do API Gateway"
  type        = string
  default     = ""
}

variable "vpc_link_name" {
  description = "Nome do VPC Link"
  type        = string
}

variable "security_group_ids" {
  description = "Security Groups do VPC Link"
  type        = list(string)
}

variable "subnet_ids" {
  description = "Subnets privadas do VPC Link"
  type        = list(string)
}

variable "alb_listener_arn" {
  description = "ARN do listener do ALB (usado quando integration_type = alb)"
  type        = string
  default     = null
}

variable "cloud_map_service_arn" {
  description = "ARN do serviço Cloud Map (usado quando integration_type = cloud_map)"
  type        = string
  default     = null
}

variable "integration_type" {
  description = "Tipo de integração: alb (via listener ARN) ou cloud_map (via service discovery)"
  type        = string
  default     = "alb"
  validation {
    condition     = contains(["alb", "cloud_map"], var.integration_type)
    error_message = "integration_type deve ser 'alb' ou 'cloud_map'"
  }
}

variable "log_group_arn" {
  description = "ARN do CloudWatch Log Group para access logs"
  type        = string
}

variable "cors_allow_origins" {
  description = "Origens permitidas para CORS"
  type        = list(string)
  default     = ["*"]
}

variable "cors_allow_methods" {
  description = "Métodos HTTP permitidos para CORS"
  type        = list(string)
  default     = ["GET", "POST", "PUT", "DELETE", "OPTIONS"]
}

variable "cors_allow_headers" {
  description = "Headers permitidos para CORS"
  type        = list(string)
  default     = ["*"]
}

variable "cors_max_age" {
  description = "Cache de preflight CORS em segundos"
  type        = number
  default     = 300
}

variable "throttling_burst_limit" {
  description = "Burst limit do throttling"
  type        = number
  default     = 100
}

variable "throttling_rate_limit" {
  description = "Rate limit do throttling (req/s)"
  type        = number
  default     = 50
}

variable "tags" {
  description = "Tags aplicadas aos recursos"
  type        = map(string)
  default     = {}
}
