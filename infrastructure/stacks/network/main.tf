# =============================================================================
# Stack de rede: VPC, subnets, gateways, rotas e Security Groups.
#
# Fluxo permitido: VPC Link -> ECS (3000) -> RDS (5432). Cada Security Group só
# aceita o Security Group da camada anterior.
# =============================================================================

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
module "vpc" {
  source         = "../../modules/network/vpc"
  vpc_cidr_block = var.vpc_cidr_block
  tags           = merge(var.tags, { Name = "${var.name}-vpc" })
}

# -----------------------------------------------------------------------------
# Subnets
# -----------------------------------------------------------------------------
module "public_subnets" {
  source                  = "../../modules/network/subnet"
  vpc_id                  = module.vpc.vpc_id
  subnet_name             = ["public-1a", "public-1b"]
  subnet_cidr             = var.subnet_cidr_blocks_public
  availability_zone       = var.availability_zones_public
  map_public_ip_on_launch = true
  tags                    = merge(var.tags, { Type = "public" })
}

module "private_subnets" {
  source                  = "../../modules/network/subnet"
  vpc_id                  = module.vpc.vpc_id
  subnet_name             = ["private-1a", "private-1b"]
  subnet_cidr             = var.subnet_cidr_blocks_private
  availability_zone       = var.availability_zones_private
  map_public_ip_on_launch = false
  tags                    = merge(var.tags, { Type = "private" })
}

# -----------------------------------------------------------------------------
# Internet Gateway e NAT Gateway
# -----------------------------------------------------------------------------
module "internet_gateway" {
  source = "../../modules/network/internet-gateway"
  vpc_id = module.vpc.vpc_id
  tags   = merge(var.tags, { Name = "${var.name}-igw" })
}

module "nat_gateway" {
  source           = "../../modules/network/nat-gateway"
  public_subnet_id = values(module.public_subnets.subnet_id)[0]
  tags             = merge(var.tags, { Name = "${var.name}-nat" })
  depends_on       = [module.internet_gateway]
}

# -----------------------------------------------------------------------------
# Route tables, rotas e associações
# -----------------------------------------------------------------------------
module "public_route_table" {
  source     = "../../modules/network/route-table"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = values(module.public_subnets.subnet_id)
  azs        = var.availability_zones_public
  tags       = merge(var.tags, { Name = "${var.name}-rt-public" })
}

module "private_route_table" {
  source     = "../../modules/network/route-table"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = values(module.private_subnets.subnet_id)
  azs        = var.availability_zones_private
  tags       = merge(var.tags, { Name = "${var.name}-rt-private" })
}

# Rotas criadas direto com os IDs reais dos gateways, no lugar dos placeholders
# ${IGW_ID} e ${NAT_GW_ID} do projeto original. O módulo network/route recebe as
# rotas como JSON, e um JSON com valor ainda desconhecido no plan (o ID de um
# gateway novo) impede o for_each de ser avaliado.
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
  source          = "../../modules/network/route-table-association"
  subnet_ids      = values(module.public_subnets.subnet_id)
  route_table_ids = module.public_route_table.route_table_ids
}

module "private_route_table_association" {
  source          = "../../modules/network/route-table-association"
  subnet_ids      = values(module.private_subnets.subnet_id)
  route_table_ids = module.private_route_table.route_table_ids
}

# -----------------------------------------------------------------------------
# Security Groups
# As descrições abaixo são imutáveis na AWS: alterá-las força recriar o grupo.
# -----------------------------------------------------------------------------
module "sg_vpc_link" {
  source      = "../../modules/security/security-group"
  name        = "${var.name}-sg-vpc-link"
  description = "VPC Link permite comunicar com ALB interno"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-sg-vpc-link" })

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
  source      = "../../modules/security/security-group"
  name        = "${var.name}-sg-ecs"
  description = "ECS Fargate aceita apenas trafego do ALB na porta 3000"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-sg-ecs" })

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
  source      = "../../modules/security/security-group"
  name        = "${var.name}-sg-rds"
  description = "RDS aceita apenas PostgreSQL vindo do ECS"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-sg-rds" })

  ingress_rules = [{
    description     = "PostgreSQL do ECS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [module.sg_ecs.security_group_id]
  }]

  egress_rules = []
}
