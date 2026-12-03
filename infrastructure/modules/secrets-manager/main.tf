# Secret no AWS Secrets Manager.
# Usado para armazenar credenciais do RDS de forma segura e injetá-las
# no ECS Task Definition via "secrets" (valueFrom), sem expô-las como
# variáveis de ambiente em texto simples.
resource "aws_secretsmanager_secret" "this" {
  name                    = var.secret_name
  description             = var.description
  recovery_window_in_days = var.recovery_window_in_days
  tags                    = var.tags
}

# Versão atual do secret com o valor JSON.
# O valor é marcado como sensitive para não aparecer nos logs do Terraform.
resource "aws_secretsmanager_secret_version" "this" {
  secret_id     = aws_secretsmanager_secret.this.id
  secret_string = var.secret_string
}
