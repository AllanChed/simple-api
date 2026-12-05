locals {
  name = var.project_name

  tags = {
    Project   = var.project_name
    ManagedBy = "terraform"
  }
}

data "aws_caller_identity" "current" {}

# =============================================================================
# VPC
# =============================================================================
module "vpc" {
  source         = "./modules/network/vpc"
  vpc_cidr_block = var.vpc_cidr_block
  tags           = merge(local.tags, { Name = "${local.name}-vpc" })
}

# =============================================================================
# Subnets
# =============================================================================
module "public_subnets" {
  source                  = "./modules/network/subnet"
  vpc_id                  = module.vpc.vpc_id
  subnet_name             = ["public-1a", "public-1b"]
  subnet_cidr             = var.subnet_cidr_blocks_public
  availability_zone       = var.availability_zones_public
  map_public_ip_on_launch = true
  tags                    = merge(local.tags, { Type = "public" })
}

module "private_subnets" {
  source                  = "./modules/network/subnet"
  vpc_id                  = module.vpc.vpc_id
  subnet_name             = ["private-1a", "private-1b"]
  subnet_cidr             = var.subnet_cidr_blocks_private
  availability_zone       = var.availability_zones_private
  map_public_ip_on_launch = false
  tags                    = merge(local.tags, { Type = "private" })
}

# =============================================================================
# Internet Gateway + NAT Gateway
# =============================================================================
module "internet_gateway" {
  source = "./modules/network/internet-gateway"
  vpc_id = module.vpc.vpc_id
  tags   = merge(local.tags, { Name = "${local.name}-igw" })
}

module "nat_gateway" {
  source           = "./modules/network/nat-gateway"
  public_subnet_id = values(module.public_subnets.subnet_id)[0]
  tags             = merge(local.tags, { Name = "${local.name}-nat" })
  depends_on       = [module.internet_gateway]
}

# =============================================================================
# Route Tables
# =============================================================================
module "public_route_table" {
  source     = "./modules/network/route-table"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = values(module.public_subnets.subnet_id)
  azs        = var.availability_zones_public
  tags       = merge(local.tags, { Name = "${local.name}-rt-public" })
}

module "private_route_table" {
  source     = "./modules/network/route-table"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = values(module.private_subnets.subnet_id)
  azs        = var.availability_zones_private
  tags       = merge(local.tags, { Name = "${local.name}-rt-private" })
}

# Rotas — IDs reais substituem os placeholders ${IGW_ID} e ${NAT_GW_ID}
# que estavam nos arquivos config/routes/*.json do projeto original.
resource "aws_route" "public_internet" {
  count                  = length(module.public_route_table.route_table_ids)
  route_table_id         = module.public_route_table.route_table_ids[count.index]
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = module.internet_gateway.internet_gateway_id
}

resource "aws_route" "private_nat" {
  count                  = length(module.private_route_table.route_table_ids)
  route_table_id         = module.private_route_table.route_table_ids[count.index]
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = module.nat_gateway.nat_gateway_id
}

module "public_route_table_association" {
  source          = "./modules/network/route-table-association"
  subnet_ids      = values(module.public_subnets.subnet_id)
  route_table_ids = module.public_route_table.route_table_ids
}

module "private_route_table_association" {
  source          = "./modules/network/route-table-association"
  subnet_ids      = values(module.private_subnets.subnet_id)
  route_table_ids = module.private_route_table.route_table_ids
}

# =============================================================================
# Security Groups
# Correção T1: SG-ALB usava porta 8080 — corrigido para 80.
# Correção T2: SG-ECS usava porta 8084 — corrigido para 3000 (porta real da app).
# =============================================================================
module "sg_alb" {
  source      = "./modules/security/security-group"
  name        = "${local.name}-sg-alb"
  description = "ALB interno aceita HTTP:80 da VPC"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(local.tags, { Name = "${local.name}-sg-alb" })

  ingress_rules = [{
    description = "HTTP da VPC (VPC Link)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr_block]
  }]

  egress_rules = [{
    description = "Para tasks ECS"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }]
}

module "sg_vpc_link" {
  source      = "./modules/security/security-group"
  name        = "${local.name}-sg-vpc-link"
  description = "VPC Link permite comunicar com ALB interno"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(local.tags, { Name = "${local.name}-sg-vpc-link" })

  ingress_rules = []

  egress_rules = [{
    description = "Acesso direto ao ECS"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr_block]
  }]
}

module "sg_ecs" {
  source      = "./modules/security/security-group"
  name        = "${local.name}-sg-ecs"
  description = "ECS Fargate aceita apenas trafego do ALB na porta 3000"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(local.tags, { Name = "${local.name}-sg-ecs" })

  ingress_rules = [{
    description     = "Trafego do VPC Link (API Gateway)"
    from_port       = 3000
    to_port         = 3000
    protocol        = "tcp"
    security_groups = [module.sg_vpc_link.security_group_id]
  }]

  egress_rules = [
    {
      description = "PostgreSQL to RDS"
      from_port   = 5432
      to_port     = 5432
      protocol    = "tcp"
      cidr_blocks = [var.vpc_cidr_block]
    },
    {
      description = "HTTPS to ECR / Secrets Manager via NAT"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    },
    {
      description = "DNS"
      from_port   = 53
      to_port     = 53
      protocol    = "udp"
      cidr_blocks = ["0.0.0.0/0"]
    },
    {
      description = "DNS TCP"
      from_port   = 53
      to_port     = 53
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    },
  ]
}

module "sg_rds" {
  source      = "./modules/security/security-group"
  name        = "${local.name}-sg-rds"
  description = "RDS aceita apenas PostgreSQL vindo do ECS"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(local.tags, { Name = "${local.name}-sg-rds" })

  ingress_rules = [{
    description     = "PostgreSQL do ECS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [module.sg_ecs.security_group_id]
  }]

  egress_rules = []
}

# =============================================================================
# ECR
# =============================================================================
module "ecr" {
  source          = "./modules/ecr"
  repository_name = local.name
  scan_on_push    = var.ecr_scan_on_push
  tags            = merge(local.tags, { Name = local.name })
}

# =============================================================================
# Secrets Manager — credenciais do banco
# =============================================================================
module "db_secret" {
  source      = "./modules/secrets-manager"
  secret_name = "/${local.name}/db"
  description = "Credenciais do PostgreSQL — ${local.name}"

  secret_string = jsonencode({
    username = var.db_username
    password = var.db_password
    dbname   = var.db_name
  })

  recovery_window_in_days = 0
  tags                    = merge(local.tags, { Name = "${local.name}-db-secret" })
}

# =============================================================================
# IAM — ECS Execution Role e Task Role
# =============================================================================
module "ecs_execution_role" {
  source    = "./modules/security/iam-role"
  role_name = "${local.name}-ecs-execution-role"
  tags      = merge(local.tags, { Name = "${local.name}-ecs-execution-role" })

  assume_role_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
  ]

  # Permissão adicional para ler o secret do banco
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadDBSecret"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      Resource = [module.db_secret.secret_arn]
    }]
  })
}

# Task Role — aplicação em runtime (sem permissões: Least Privilege)
module "ecs_task_role" {
  source    = "./modules/security/iam-role"
  role_name = "${local.name}-ecs-task-role"
  tags      = merge(local.tags, { Name = "${local.name}-ecs-task-role" })

  assume_role_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  policy_json         = null
  managed_policy_arns = []
}

# =============================================================================
# RDS — PostgreSQL
# =============================================================================
module "rds" {
  source = "./modules/rds"

  identifier     = "${local.name}-postgres"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class

  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_allocated_storage * 2

  db_name     = var.db_name
  db_username = var.db_username
  db_password = var.db_password

  subnet_ids         = values(module.private_subnets.subnet_id)
  security_group_ids = [module.sg_rds.security_group_id]

  backup_retention_period = var.rds_backup_retention_period
  skip_final_snapshot     = true
  apply_immediately       = true

  tags = merge(local.tags, { Name = "${local.name}-postgres" })
}

# =============================================================================
# ALB, Target Group e Listener — REMOVIDOS (substituídos por Cloud Map)
# Mantidos comentados por questões de auditoria/rollback
# =============================================================================
# module "alb" {
#   source             = "./modules/network/alb"
#   name               = "${local.name}-alb"
#   internal           = true
#   security_group_ids = [module.sg_alb.security_group_id]
#   subnet_ids         = values(module.private_subnets.subnet_id)
#   tags               = merge(local.tags, { Name = "${local.name}-alb" })
# }

# module "target_group" {
#   source      = "./modules/network/target-group"
#   name        = "${local.name}-tg"
#   port        = 3000
#   protocol    = "HTTP"
#   vpc_id      = module.vpc.vpc_id
#   target_type = "ip"

#   health_check_path                = "/health"
#   health_check_matcher             = "200"
#   health_check_interval            = 30
#   health_check_timeout             = 5
#   health_check_healthy_threshold   = 2
#   health_check_unhealthy_threshold = 3

#   tags = merge(local.tags, { Name = "${local.name}-tg" })
# }

# module "alb_listener" {
#   source            = "./modules/network/listener"
#   load_balancer_arn = module.alb.alb_arn
#   target_group_arn  = module.target_group.target_group_arn
#   port              = 80
#   protocol          = "HTTP"
#   tags              = merge(local.tags, { Name = "${local.name}-listener" })
# }

# =============================================================================
# Cloud Map (Service Discovery) — substitui o ALB para reduzir custos
# API Gateway descobre automaticamente os IPs das tasks ECS via DNS privado
# =============================================================================
module "service_discovery" {
  source = "./modules/service-discovery"

  namespace_name = "simple-api.local"
  service_name   = local.name
  vpc_id         = module.vpc.vpc_id
  dns_ttl        = 10

  health_check_custom_config_failure_threshold = 1

  tags = merge(local.tags, { Name = "${local.name}-service-discovery" })
}

# =============================================================================
# ECS Fargate — cluster, task definition, service e autoscaling
# =============================================================================
module "ecs" {
  source = "./modules/ecs"

  cluster_name    = "${local.name}-cluster"
  service_name    = "${local.name}-service"
  region          = var.region
  container_name  = local.name
  container_image = var.ecs_container_image
  container_port  = 3000

  task_cpu      = var.ecs_task_cpu
  task_memory   = var.ecs_task_memory
  desired_count = var.ecs_desired_count

  execution_role_arn = module.ecs_execution_role.role_arn
  task_role_arn      = module.ecs_task_role.role_arn

  subnet_ids         = values(module.private_subnets.subnet_id)
  security_group_ids = [module.sg_ecs.security_group_id]
  assign_public_ip   = false

  service_registry_arn              = module.service_discovery.service_discovery_arn
  health_check_grace_period_seconds = 60

  environment_variables = [
    { name = "API_PORT", value = "3000" },
    { name = "DB_PORT", value = "5432" },
    { name = "DB_HOST", value = module.rds.db_instance_address },
    { name = "DB_DATABASE", value = var.db_name },
    { name = "DB_USER", value = var.db_username },
  ]

  secrets = [{
    name      = "DB_PASSWORD"
    valueFrom = "${module.db_secret.secret_arn}:password::"
  }]

  autoscaling_enabled       = true
  autoscaling_min_capacity  = var.autoscaling_min_capacity
  autoscaling_max_capacity  = var.autoscaling_max_capacity
  autoscaling_cpu_target    = var.autoscaling_cpu_target
  autoscaling_memory_target = var.autoscaling_memory_target

  log_retention_in_days = 7
  tags                  = merge(local.tags, { Name = "${local.name}-ecs" })

  depends_on = [module.service_discovery]
}

# =============================================================================
# IAM — GitHub Actions OIDC
# =============================================================================
module "github_oidc" {
  source = "./modules/iam-github-oidc"

  role_name      = "${local.name}-github-actions"
  github_org     = var.github_org
  github_repo    = var.github_repo
  github_org_id  = var.github_org_id
  github_repo_id = var.github_repo_id
  github_branch  = var.github_branch
  aws_region     = var.region

  ecr_repository_name     = module.ecr.repository_name
  ecs_execution_role_name = module.ecs_execution_role.role_name
  ecs_task_role_name      = module.ecs_task_role.role_name
  tf_state_bucket         = var.tf_state_bucket
  tf_lock_table           = var.tf_lock_table

  tags = merge(local.tags, { Name = "${local.name}-github-actions" })
}

# =============================================================================
# API Gateway — substitui o ALB para reduzir custos
# Free Tier: 1M requests/mês nos primeiros 12 meses
# Pay-per-use depois: $1.00 por milhão de requests
# =============================================================================
resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${local.name}"
  retention_in_days = 7
  tags              = merge(local.tags, { Name = "${local.name}-api-gateway-logs" })
}

module "api_gateway" {
  source = "./modules/api-gateway"

  api_name      = "${local.name}-api"
  description   = "API Gateway HTTP para ${local.name} — integração via Cloud Map (sem ALB)"
  vpc_link_name = "${local.name}-vpc-link"

  integration_type      = "cloud_map"
  cloud_map_service_arn = module.service_discovery.service_discovery_arn
  security_group_ids    = [module.sg_vpc_link.security_group_id]
  subnet_ids            = values(module.private_subnets.subnet_id)
  log_group_arn         = aws_cloudwatch_log_group.api_gateway.arn

  cors_allow_origins = ["*"]
  cors_allow_methods = ["GET", "POST", "PUT", "DELETE", "OPTIONS", "HEAD"]
  cors_allow_headers = ["*"]

  throttling_burst_limit = 100
  throttling_rate_limit  = 50

  tags = merge(local.tags, { Name = "${local.name}-api-gateway" })

  depends_on = [module.service_discovery]
}

# =============================================================================
# Monitoramento — CloudWatch Alarms + SNS
# =============================================================================
module "monitoring" {
  source      = "./modules/monitoring"
  prefix      = local.name
  alert_email = var.alert_email

  ecs_cluster_name        = module.ecs.cluster_name
  ecs_service_name        = module.ecs.service_name
  ecs_min_tasks           = var.autoscaling_min_capacity
  alb_arn_suffix          = null
  target_group_arn_suffix = null
  rds_instance_id         = module.rds.db_instance_id

  tags = local.tags
}
