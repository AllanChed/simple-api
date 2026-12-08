# simple-api — Infraestrutura (Terraform)

Provisiona na AWS a API do desafio: API Gateway → VPC Link → ECS Fargate → RDS PostgreSQL, em uma VPC própria.
A arquitetura, as decisões, os custos e as pendências estão no [README da raiz](../README.md). O plano de recuperação de desastres está em [`../docs/disaster-recovery.md`](../docs/disaster-recovery.md).

## Estrutura

```
infrastructure/
├── main.tf            # composição: só liga os stacks e os módulos
├── variables.tf  outputs.tf  versions.tf
├── backend.hcl        # state remoto (S3 + DynamoDB)
├── terraform.tfvars   # valores do ambiente (sem segredos)
├── stacks/            # composição por domínio
│   ├── network/       # VPC, subnets, IGW, NAT, rotas e Security Groups
│   ├── data/          # segredo do banco e RDS
│   ├── iam/           # roles do ECS
│   ├── compute/       # ECR, Cloud Map e ECS
│   └── edge/          # API Gateway
└── modules/           # blocos reutilizáveis (um tipo de recurso cada)
```

**Onde mexer:** o *stack* decide o que existe e com quais valores; o *módulo* sabe como criar um tipo de recurso.
Para alterar uma regra de rede, `stacks/network/main.tf`. Para o ECS, `stacks/compute/main.tf`.

## Como executar

Pré-requisitos: Terraform 1.5 ou mais novo, credenciais AWS e os recursos de bootstrap (bucket do state, tabela de lock e OIDC Provider), descritos na seção 5.2 do README da raiz.

```bash
cd infrastructure
export TF_VAR_db_password='<senha forte>'      # nunca no tfvars
terraform init "-backend-config=backend.hcl"   # as aspas evitam que o PowerShell quebre o argumento
terraform plan
terraform apply
```

A senha digitada vira a senha do RDS e do segredo. Se o `plan` listar `aws_db_instance` ou `secretsmanager_secret_version` sem que você queira trocar a senha, **não aplique**.

Antes de enviar uma alteração: `terraform fmt -recursive` e `terraform validate`.

## Depois do apply

| Saída | Uso |
|---|---|
| `terraform output api_gateway_url` | URL pública da API |
| `terraform output github_actions_role_arn` | Valor do secret `AWS_ROLE_ARN` no GitHub |
| `terraform output ecr_repository_url` | Repositório das imagens |

O serviço ECS nasce com a imagem `placeholder:latest` e só fica saudável depois do primeiro deploy da pipeline.
