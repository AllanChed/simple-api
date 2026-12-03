variable "role_name" {
  description = "Nome da IAM Role"
  type        = string
}

variable "assume_role_policy_json" {
  description = "Política de trust (assume role) em JSON"
  type        = string
}

variable "policy_json" {
  description = "Política inline em JSON (null = sem policy inline)"
  type        = string
  default     = null
}

variable "managed_policy_arns" {
  description = "Lista de ARNs de policies gerenciadas AWS a anexar à role"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags aplicadas à IAM Role"
  type        = map(string)
  default     = {}
}
