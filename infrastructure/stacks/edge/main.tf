# =============================================================================
# Stack de borda: API Gateway HTTP API, que substitui o ALB para reduzir custo.
# Free Tier: 1M requisições por mês nos primeiros 12 meses (conforme o plano da
# conta); depois, US$ 1,00 por milhão.
# =============================================================================

# Log group dos access logs do stage. Só o API Gateway o usa, por isso vive aqui.
resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${var.name}"
  retention_in_days = 7
  tags              = merge(var.tags, { Name = "${var.name}-api-gateway-logs" })
}

module "api_gateway" {
  source = "../../modules/api-gateway"

  api_name      = "${var.name}-api"
  description   = "API Gateway HTTP para ${var.name} — integração via Cloud Map (sem ALB)"
  vpc_link_name = "${var.name}-vpc-link"

  integration_type      = "cloud_map"
  cloud_map_service_arn = var.cloud_map_service_arn
  security_group_ids    = [var.vpc_link_security_group_id]
  subnet_ids            = var.subnet_ids
  log_group_arn         = aws_cloudwatch_log_group.api_gateway.arn

  cors_allow_origins = ["*"]
  cors_allow_methods = ["GET", "POST", "PUT", "DELETE", "OPTIONS", "HEAD"]
  cors_allow_headers = ["*"]

  throttling_burst_limit = 100
  throttling_rate_limit  = 50

  tags = merge(var.tags, { Name = "${var.name}-api-gateway" })
}
