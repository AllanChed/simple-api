variable "secret_name" {
  description = "Nome do secret no Secrets Manager (ex: /simple-api/dev/db)"
  type        = string
}

variable "description" {
  description = "Descrição do secret"
  type        = string
  default     = ""
}

variable "secret_string" {
  description = "Valor do secret em formato JSON (ex: {\"password\":\"...\"}) — sensitive"
  type        = string
  sensitive   = true
}

variable "recovery_window_in_days" {
  description = "Janela de recuperação antes da deleção permanente (0 = deleção imediata, útil em dev)"
  type        = number
  default     = 0
}

variable "tags" {
  description = "Tags aplicadas ao secret"
  type        = map(string)
  default     = {}
}
