# =============================================================================
# IAM Role para GitHub Actions via OIDC
#
# Permite que o GitHub Actions assuma esta role sem Access Keys estáticas.
# O token JWT emitido pelo GitHub é validado pela AWS através do OIDC Provider.
#
# Pré-requisito: o OIDC Provider do GitHub deve existir na conta AWS.
# Se ainda não existir, crie-o uma vez com:
#   aws iam create-open-id-connect-provider \
#     --url https://token.actions.githubusercontent.com \
#     --client-id-list sts.amazonaws.com \
#     --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
# =============================================================================

data "aws_caller_identity" "current" {}

locals {
  oidc_provider_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"

  # Repositórios criados após 15/07/2026 (ou que optaram) usam o sub "imutável":
  #   repo:<org>@<org_id>/<repo>@<repo_id>:ref:refs/heads/<branch>
  # Repositórios antigos usam: repo:<org>/<repo>:ref:refs/heads/<branch>
  # Se os dois IDs forem informados, usa o formato imutável.
  github_repo_subject = (
    var.github_org_id != null && var.github_repo_id != null
    ? "${var.github_org}@${var.github_org_id}/${var.github_repo}@${var.github_repo_id}"
    : "${var.github_org}/${var.github_repo}"
  )

  github_sub = "repo:${local.github_repo_subject}:ref:refs/heads/${var.github_branch}"
}

resource "aws_iam_role" "github_actions" {
  name = var.role_name
  tags = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GitHubOIDC"
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            # Restringe ao repositório e à branch configurados (sem curinga).
            # Apenas pushes na branch indicada conseguem assumir a role;
            # PRs e outras branches não.
            "token.actions.githubusercontent.com:sub" = local.github_sub
          }
        }
      }
    ]
  })
}

# Policy com permissões mínimas para build, push ECR e deploy ECS.
# Principle of Least Privilege: apenas as ações necessárias, nos recursos corretos.
resource "aws_iam_policy" "github_actions" {
  name        = "${var.role_name}-policy"
  description = "Permissões para a pipeline GitHub Actions — ${var.github_org}/${var.github_repo}"
  tags        = var.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # ECR — autenticação e push de imagens
      {
        Sid      = "ECRAuth"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = ["*"]
      },
      {
        Sid    = "ECRPush"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeRepositories",
          "ecr:ListImages"
        ]
        Resource = ["arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/${var.ecr_repository_name}"]
      },
      # ECS — deploy e monitoramento de estabilidade
      {
        Sid    = "ECSDeployRead"
        Effect = "Allow"
        Action = [
          "ecs:DescribeTaskDefinition",
          "ecs:DescribeServices",
          "ecs:DescribeTasks",
          "ecs:ListTasks"
        ]
        Resource = ["*"]
      },
      {
        Sid    = "ECSDeployWrite"
        Effect = "Allow"
        Action = [
          "ecs:RegisterTaskDefinition",
          "ecs:UpdateService"
        ]
        Resource = ["*"]
      },
      # IAM PassRole — necessário para registrar task definitions com execution role
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = ["iam:PassRole"]
        Resource = [
          "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.ecs_execution_role_name}",
          "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.ecs_task_role_name}"
        ]
      },
      # Terraform — permissões para gerenciar o state no S3 e locking no DynamoDB
      {
        Sid    = "TerraformStateS3"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.tf_state_bucket}",
          "arn:aws:s3:::${var.tf_state_bucket}/*"
        ]
      },
      {
        Sid    = "TerraformStateDynamoDB"
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:DeleteItem",
          "dynamodb:DescribeTable"
        ]
        Resource = ["arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${var.tf_lock_table}"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "github_actions" {
  role       = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions.arn
}
