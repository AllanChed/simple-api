# =============================================================================
# AWS Cloud Map (Service Discovery) para ECS Fargate
#
# Permite que o API Gateway descubra dinamicamente os IPs das tasks ECS
# via DNS privado, eliminando a necessidade do ALB.
# =============================================================================

resource "aws_service_discovery_private_dns_namespace" "main" {
  name        = var.namespace_name
  description = "Namespace privado para service discovery do ECS"
  vpc         = var.vpc_id
  tags        = var.tags
}

resource "aws_service_discovery_service" "main" {
  name = var.service_name
  tags = var.tags

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.main.id

    dns_records {
      ttl  = var.dns_ttl
      type = "A"
    }

    routing_policy = "MULTIVALUE"
  }

  health_check_custom_config {
    failure_threshold = var.health_check_custom_config_failure_threshold
  }
}
