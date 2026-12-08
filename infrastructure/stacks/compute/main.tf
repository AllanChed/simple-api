# =============================================================================
# Stack de computação: repositório de imagens, descoberta de serviço e ECS.
# =============================================================================

# -----------------------------------------------------------------------------
# ECR
# -----------------------------------------------------------------------------
module "ecr" {
  source          = "../../modules/ecr"
  repository_name = var.name
  scan_on_push    = var.ecr_scan_on_push
  tags            = merge(var.tags, { Name = var.name })
}

# -----------------------------------------------------------------------------
# Cloud Map (Service Discovery). O API Gateway descobre o IP e a porta das tasks
# por aqui, no lugar de um ALB.
# -----------------------------------------------------------------------------
module "service_discovery" {
  source = "../../modules/service-discovery"

  namespace_name = "simple-api.local"
  service_name   = var.name
  vpc_id         = var.vpc_id
  dns_ttl        = 10

  health_check_custom_config_failure_threshold = 1

  tags = merge(var.tags, { Name = "${var.name}-service-discovery" })
}

# -----------------------------------------------------------------------------
# ECS Fargate — cluster, task definition, service e autoscaling
# -----------------------------------------------------------------------------
module "ecs" {
  source = "../../modules/ecs"

  cluster_name    = "${var.name}-cluster"
  service_name    = "${var.name}-service"
  region          = var.region
  container_name  = var.name
  container_image = var.container_image
  container_port  = 3000

  task_cpu      = var.task_cpu
  task_memory   = var.task_memory
  desired_count = var.desired_count

  execution_role_arn = var.execution_role_arn
  task_role_arn      = var.task_role_arn

  subnet_ids         = var.subnet_ids
  security_group_ids = [var.security_group_id]
  assign_public_ip   = false

  service_registry_arn              = module.service_discovery.service_discovery_arn
  health_check_grace_period_seconds = 60

  environment_variables = [
    { name = "API_PORT", value = "3000" },
    { name = "DB_PORT", value = "5432" },
    { name = "DB_HOST", value = var.db_host },
    { name = "DB_DATABASE", value = var.db_name },
    { name = "DB_USER", value = var.db_username },
  ]

  secrets = [{
    name      = "DB_PASSWORD"
    valueFrom = "${var.db_secret_arn}:password::"
  }]

  autoscaling_enabled       = true
  autoscaling_min_capacity  = var.autoscaling_min_capacity
  autoscaling_max_capacity  = var.autoscaling_max_capacity
  autoscaling_cpu_target    = var.autoscaling_cpu_target
  autoscaling_memory_target = var.autoscaling_memory_target

  log_retention_in_days = 7
  tags                  = merge(var.tags, { Name = "${var.name}-ecs" })

  depends_on = [module.service_discovery]
}
