resource "aws_vpc" "this" {
  cidr_block       = var.vpc_cidr_block
  instance_tenancy = "default"

  # Necessário para que o ECS Fargate resolva endpoints AWS (ECR, Secrets Manager,
  # CloudWatch) via DNS dentro da VPC. Sem estes flags, o pull de imagem e a leitura
  # de secrets falham silenciosamente nas subnets privadas.
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = var.tags
}