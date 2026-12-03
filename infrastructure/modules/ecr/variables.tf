variable "repository_name" {
  description = "Nome do repositório ECR"
  type        = string
}

variable "image_tag_mutability" {
  description = "Mutabilidade das tags de imagem (MUTABLE ou IMMUTABLE)"
  type        = string
  default     = "MUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability deve ser MUTABLE ou IMMUTABLE."
  }
}

variable "scan_on_push" {
  description = "Habilita scan de vulnerabilidades a cada push"
  type        = bool
  default     = true
}

variable "max_image_count" {
  description = "Número máximo de imagens tagged a manter no repositório"
  type        = number
  default     = 10
}

variable "tags" {
  description = "Tags aplicadas ao repositório ECR"
  type        = map(string)
  default     = {}
}
