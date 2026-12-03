terraform {
  required_version = ">= 1.5"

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
