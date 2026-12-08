# =============================================================================
# Stack de IAM da aplicação: roles do ECS (execução e aplicação).
# A role da pipeline (GitHub OIDC) tem módulo próprio: modules/iam-github-oidc.
# =============================================================================

data "aws_caller_identity" "current" {}

# Trust policy das duas roles. As condições impedem o "confused deputy": só
# tasks do ECS desta conta e região assumem as roles.
locals {
  ecs_tasks_assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:aws:ecs:${var.region}:${data.aws_caller_identity.current.account_id}:*" }
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

# Execution role: usada pelo ECS para puxar a imagem, ler o segredo e gravar logs.
module "ecs_execution_role" {
  source    = "../../modules/security/iam-role"
  role_name = "${var.name}-ecs-execution-role"
  tags      = merge(var.tags, { Name = "${var.name}-ecs-execution-role" })

  assume_role_policy_json = local.ecs_tasks_assume_role_policy

  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
  ]

  # Permissão adicional: ler somente o segredo do banco
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadDBSecret"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [var.db_secret_arn]
    }]
  })
}

# Task role: identidade da aplicação em execução. Sem permissões (menor privilégio).
module "ecs_task_role" {
  source    = "../../modules/security/iam-role"
  role_name = "${var.name}-ecs-task-role"
  tags      = merge(var.tags, { Name = "${var.name}-ecs-task-role" })

  assume_role_policy_json = local.ecs_tasks_assume_role_policy

  policy_json         = null
  managed_policy_arns = []
}
