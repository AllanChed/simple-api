variable "name" {
  description = "Prefixo dos nomes dos recursos (project_name)"
  type        = string
}

variable "tags" {
  description = "Tags comuns aplicadas aos recursos"
  type        = map(string)
}

variable "region" {
  description = "Região AWS (usada na condição aws:SourceArn da trust policy)"
  type        = string
}

variable "db_secret_arn" {
  description = "ARN do segredo que a execution role pode ler"
  type        = string
}
