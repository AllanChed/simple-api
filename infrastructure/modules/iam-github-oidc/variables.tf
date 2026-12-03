variable "role_name" {
  description = "Nome da IAM Role assumida pelo GitHub Actions"
  type        = string
  default     = "github-actions-simple-api"
}

variable "github_org" {
  description = "Organização ou usuário do GitHub (ex: minha-org)"
  type        = string
}

variable "github_repo" {
  description = "Nome do repositório GitHub (ex: simple-api)"
  type        = string
}

variable "aws_region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

variable "ecr_repository_name" {
  description = "Nome do repositório ECR que a pipeline pode fazer push"
  type        = string
}

variable "ecs_execution_role_name" {
  description = "Nome da ECS Execution Role para a cláusula iam:PassRole"
  type        = string
}

variable "ecs_task_role_name" {
  description = "Nome da ECS Task Role para a cláusula iam:PassRole"
  type        = string
}

variable "tf_state_bucket" {
  description = "Nome do bucket S3 do state Terraform"
  type        = string
}

variable "tf_lock_table" {
  description = "Nome da tabela DynamoDB de locking do Terraform"
  type        = string
}

variable "tags" {
  description = "Tags aplicadas aos recursos IAM"
  type        = map(string)
  default     = {}
}
