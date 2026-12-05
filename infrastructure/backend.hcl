# Configuração do backend remoto do Terraform (state no S3, lock no DynamoDB).
# Uso:  terraform init -backend-config=backend.hcl
#
# Não contém segredos. Para outra conta ou região, copie este arquivo
# (por exemplo backend-dr.hcl) e ajuste bucket, key, region e dynamodb_table.
bucket         = "simple-api-tfstate-648423930315"
key            = "simple-api/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "simple-api-tfstate-lock"
encrypt        = true
