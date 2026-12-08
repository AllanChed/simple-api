# =============================================================================
# Composição raiz. Aqui só se ligam os stacks (infrastructure/stacks/*) e os
# módulos reutilizáveis (infrastructure/modules/*). Os recursos ficam nos
# diretórios deles.
#
#   network  -> VPC, subnets, gateways, rotas e Security Groups
#   data     -> segredo do banco e RDS
#   iam      -> roles do ECS
#   compute  -> ECR, Cloud Map e ECS
#   edge     -> API Gateway
#
# Ordem de dependência: network -> data -> iam -> compute -> edge
# =============================================================================

locals {
  name = var.project_name

  tags = {
    Project   = var.project_name
    ManagedBy = "terraform"
  }
}

# -----------------------------------------------------------------------------
# Rede
# -----------------------------------------------------------------------------
module "network" {
  source = "./stacks/network"

  name = local.name
  tags = local.tags

  vpc_cidr_block             = var.vpc_cidr_block
  availability_zones_public  = var.availability_zones_public
  availability_zones_private = var.availability_zones_private
  subnet_cidr_blocks_public  = var.subnet_cidr_blocks_public
  subnet_cidr_blocks_private = var.subnet_cidr_blocks_private
}

# -----------------------------------------------------------------------------
# Dados: segredo e banco
# -----------------------------------------------------------------------------
module "data" {
  source = "./stacks/data"

  name = local.name
  tags = local.tags

  db_name                     = var.db_name
  db_username                 = var.db_username
  db_password                 = var.db_password
  rds_engine_version          = var.rds_engine_version
  rds_instance_class          = var.rds_instance_class
  rds_allocated_storage       = var.rds_allocated_storage
  rds_backup_retention_period = var.rds_backup_retention_period

  subnet_ids        = module.network.private_subnet_ids
  security_group_id = module.network.sg_rds_id
}

# -----------------------------------------------------------------------------
# IAM da aplicação: roles do ECS
# -----------------------------------------------------------------------------
module "iam" {
  source = "./stacks/iam"

  name = local.name
  tags = local.tags

  region        = var.region
  db_secret_arn = module.data.secret_arn
}

# -----------------------------------------------------------------------------
# Computação: ECR, Cloud Map e ECS
# -----------------------------------------------------------------------------
module "compute" {
  source = "./stacks/compute"

  name   = local.name
  tags   = local.tags
  region = var.region

  vpc_id             = module.network.vpc_id
  subnet_ids         = module.network.private_subnet_ids
  security_group_id  = module.network.sg_ecs_id
  execution_role_arn = module.iam.execution_role_arn
  task_role_arn      = module.iam.task_role_arn
  ecr_scan_on_push   = var.ecr_scan_on_push

  container_image = var.ecs_container_image
  task_cpu        = var.ecs_task_cpu
  task_memory     = var.ecs_task_memory
  desired_count   = var.ecs_desired_count

  db_host       = module.data.db_instance_address
  db_name       = var.db_name
  db_username   = var.db_username
  db_secret_arn = module.data.secret_arn

  autoscaling_min_capacity  = var.autoscaling_min_capacity
  autoscaling_max_capacity  = var.autoscaling_max_capacity
  autoscaling_cpu_target    = var.autoscaling_cpu_target
  autoscaling_memory_target = var.autoscaling_memory_target
}

# -----------------------------------------------------------------------------
# Borda: API Gateway
# -----------------------------------------------------------------------------
module "edge" {
  source = "./stacks/edge"

  name = local.name
  tags = local.tags

  subnet_ids                 = module.network.private_subnet_ids
  vpc_link_security_group_id = module.network.sg_vpc_link_id
  cloud_map_service_arn      = module.compute.service_discovery_arn
}

# -----------------------------------------------------------------------------
# Pipeline: role do GitHub Actions (OIDC)
# -----------------------------------------------------------------------------
module "github_oidc" {
  source = "./modules/iam-github-oidc"

  role_name      = "${local.name}-github-actions"
  github_org     = var.github_org
  github_repo    = var.github_repo
  github_org_id  = var.github_org_id
  github_repo_id = var.github_repo_id
  github_branch  = var.github_branch
  aws_region     = var.region

  ecr_repository_name     = module.compute.ecr_repository_name
  ecs_execution_role_name = module.iam.execution_role_name
  ecs_task_role_name      = module.iam.task_role_name
  ecs_cluster_name        = module.compute.ecs_cluster_name
  ecs_service_name        = module.compute.ecs_service_name

  tags = merge(local.tags, { Name = "${local.name}-github-actions" })
}

# -----------------------------------------------------------------------------
# Monitoramento: alarmes do CloudWatch e SNS
# -----------------------------------------------------------------------------
module "monitoring" {
  source      = "./modules/monitoring"
  prefix      = local.name
  alert_email = var.alert_email

  ecs_cluster_name        = module.compute.ecs_cluster_name
  ecs_service_name        = module.compute.ecs_service_name
  ecs_min_tasks           = var.autoscaling_min_capacity
  api_gateway_id          = module.edge.api_id
  rds_instance_identifier = module.data.db_instance_identifier

  tags = local.tags
}
