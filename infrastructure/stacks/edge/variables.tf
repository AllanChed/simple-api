variable "name" {
  description = "Prefixo dos nomes dos recursos (project_name)"
  type        = string
}

variable "tags" {
  description = "Tags comuns aplicadas aos recursos"
  type        = map(string)
}

variable "subnet_ids" {
  description = "Subnets privadas do VPC Link"
  type        = list(string)
}

variable "vpc_link_security_group_id" {
  description = "Security Group do VPC Link"
  type        = string
}

variable "cloud_map_service_arn" {
  description = "ARN do serviço do Cloud Map, alvo da integração"
  type        = string
}
