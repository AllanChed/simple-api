variable "name" {
  description = "Prefixo dos nomes dos recursos (project_name)"
  type        = string
}

variable "tags" {
  description = "Tags comuns aplicadas aos recursos"
  type        = map(string)
}

variable "vpc_cidr_block" {
  description = "CIDR da VPC"
  type        = string
}

variable "availability_zones_public" {
  description = "AZs das subnets públicas"
  type        = list(string)
}

variable "availability_zones_private" {
  description = "AZs das subnets privadas"
  type        = list(string)
}

variable "subnet_cidr_blocks_public" {
  description = "CIDRs das subnets públicas"
  type        = list(string)
}

variable "subnet_cidr_blocks_private" {
  description = "CIDRs das subnets privadas"
  type        = list(string)
}
