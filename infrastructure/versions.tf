terraform {
  required_version = ">= 1.5"

  # Backend parcial: bucket, key, regiao e tabela de lock ficam em backend.hcl,
  # um arquivo por conta ou regiao. Uso:
  #   terraform init -backend-config=backend.hcl
  backend "s3" {}

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.92"
    }
  }

}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "simple-api"
      ManagedBy = "terraform"
    }
  }
}
