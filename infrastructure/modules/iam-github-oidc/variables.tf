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

variable "github_org_id" {
  description = "ID numérico do dono do repositório (campo owner.id da API do GitHub). Usado no sub imutável; null = formato antigo."
  type        = string
  default     = null
}

variable "github_repo_id" {
  description = "ID numérico do repositório (campo id da API do GitHub). Usado no sub imutável; null = formato antigo."
  type        = string
  default     = null
}

variable "github_branch" {
  description = "Branch autorizada a assumir a role"
  type        = string
  default     = "main"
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

variable "ecs_cluster_name" {
  description = "Nome do cluster ECS. Define o ARN do serviço que a pipeline pode atualizar"
  type        = string
}

variable "ecs_service_name" {
  description = "Nome do serviço ECS que a pipeline pode atualizar"
  type        = string
}

variable "tags" {
  description = "Tags aplicadas aos recursos IAM"
  type        = map(string)
  default     = {}
}
