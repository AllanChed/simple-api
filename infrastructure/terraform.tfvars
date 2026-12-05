# =============================================================================
# terraform.tfvars — configuração do ambiente do desafio técnico KXC
#
# Preencha os valores marcados com TODO antes de executar o terraform apply.
# Nunca commite este arquivo com db_password preenchido.
# Use: export TF_VAR_db_password="sua_senha"
# =============================================================================

# Projeto
project_name = "simple-api"
region       = "us-east-1"

# Rede
vpc_cidr_block             = "10.100.0.0/16"
availability_zones_public  = ["us-east-1a", "us-east-1b"]
availability_zones_private = ["us-east-1a", "us-east-1b"]
subnet_cidr_blocks_public  = ["10.100.1.0/24", "10.100.2.0/24"]
subnet_cidr_blocks_private = ["10.100.11.0/24", "10.100.12.0/24"]

# Banco de dados
db_name     = "simpleapi"
db_username = "simpleapi"
# db_password → export TF_VAR_db_password="..."   (nunca hardcode aqui)

# ECS
ecs_task_cpu    = 256
ecs_task_memory = 512

# Autoscaling
autoscaling_min_capacity = 1
autoscaling_max_capacity = 3
autoscaling_cpu_target   = 60

# GitHub Actions OIDC
github_org  = "AllanChed"
github_repo = "simple-api"
# IDs imutáveis usados no claim sub do token OIDC (repositório criado após 15/07/2026).
# Fonte: https://api.github.com/repos/AllanChed/simple-api (owner.id e id)
github_org_id   = "97426808"
github_repo_id  = "1475966697"
github_branch   = "main"
tf_state_bucket = "simple-api-tfstate-648423930315"
