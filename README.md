<p align="center">
  <img src="https://media.licdn.com/dms/image/v2/D4D0BAQFqqkJoRRTbvg/company-logo_200_200/B4DZzUkmmOIwAI-/0/1773092891383/kxctecnologia_logo?e=2147483647&v=beta&t=ur-oxF2eamhQF4g4fDQjh6sy1lmH9W7pnOIrNAYOOzg" alt="KXC Tecnologia" width="120" />
</p>

# simple-api — Desafio Técnico KXC

API Node.js + Express conectada ao PostgreSQL, containerizada com Docker e provisionada na AWS via Terraform.

---

## Sumário

1. [A aplicação](#1-a-aplicação)
2. [Arquitetura](#2-arquitetura)
3. [Diagrama](#3-diagrama)
4. [Erros intencionais identificados](#4-erros-intencionais-identificados)
5. [Rodando localmente](#5-rodando-localmente)
6. [Estrutura do repositório](#6-estrutura-do-repositório)
7. [Pré-requisitos para o deploy](#7-pré-requisitos-para-o-deploy)
8. [Provisionando a infraestrutura](#8-provisionando-a-infraestrutura)
9. [Pipeline CI/CD](#9-pipeline-cicd)
10. [Autoscaling](#10-autoscaling)
11. [Disaster Recovery](#11-disaster-recovery)
12. [Decisões de arquitetura e trade-offs](#12-decisões-de-arquitetura-e-trade-offs)
13. [Estimativa de custos](#13-estimativa-de-custos)
14. [Pendências conhecidas](#14-pendências-conhecidas)

---

## 1. A aplicação

API Node.js com três endpoints:

| Endpoint | Resposta |
|----------|----------|
| `GET /` | `{ message: "API OK!", request_id: N }` |
| `GET /health` | `{ status: "healthy" }` — sem dependência de banco |
| `GET /connect` | Versão do PostgreSQL ou erro 500 |

Configurada inteiramente por variáveis de ambiente. Em produção as credenciais do banco chegam via AWS Secrets Manager — nunca em texto simples.

---

## 2. Arquitetura

```
Internet → ALB (HTTP :80) → ECS Fargate (porta 3000) → RDS PostgreSQL (:5432)
```

- **VPC isolada** com subnets públicas (ALB) e privadas (ECS + RDS) em 2 AZs.
- **NAT Gateway** em uma AZ para saída do ECS (pull de imagem ECR, chamadas AWS).
- **Security Groups** segregados: ALB só fala com ECS na porta 3000; ECS só fala com RDS na 5432.
- **Secrets Manager** guarda a senha do banco; o ECS injeta via `valueFrom` — não aparece em logs.
- **ECR** armazena as imagens com lifecycle policy (máx. 10 imagens tagged).
- **CloudWatch Logs** coleta os logs da aplicação; 9 alarmes monitoram CPU, memória, 5xx, latência e espaço em disco do RDS.

---

## 3. Diagrama

```mermaid
flowchart TD
    Internet(["🌐 Internet"])

    subgraph AWS["AWS — us-east-1"]
        subgraph VPC["VPC 10.100.0.0/16"]

            subgraph PUB["Subnets Públicas"]
                IGW["Internet Gateway"]
                NAT["NAT Gateway"]
                ALB["ALB\nHTTP :80"]
            end

            subgraph PRIV["Subnets Privadas"]
                ECS["ECS Fargate\nsimple-api :3000"]
                RDS[("RDS PostgreSQL\n:5432")]
            end

            SG1["SG-ALB\n0.0.0.0/0 → :80"]
            SG2["SG-ECS\nSG-ALB → :3000"]
            SG3["SG-RDS\nSG-ECS → :5432"]
        end

        ECR["ECR"]
        SM["Secrets Manager"]
        CW["CloudWatch Logs\n+ 9 Alarmes"]
    end

    GHA["GitHub Actions\nOIDC"]

    Internet --> ALB
    ALB --> ECS
    ECS --> RDS
    ECS -- pull imagem --> ECR
    ECS -- lê senha --> SM
    ECS -- logs --> CW
    ECS -- saída HTTPS --> NAT --> Internet
    GHA -- push imagem --> ECR
    GHA -- deploy --> ECS

    SG1 -. protege .-> ALB
    SG2 -. protege .-> ECS
    SG3 -. protege .-> RDS
```

---

## 4. Erros intencionais identificados

O repositório original documentava erros propositais para avaliar análise crítica. Todos foram identificados e corrigidos:

| # | Arquivo original | Problema | Correção |
|---|-----------------|----------|----------|
| T1 | `rules-sg-alb.json` | Porta HTTP `8080` em vez de `80` | SG-ALB configurado com porta `80` no `main.tf` |
| T2 | `rules-sg-ecs.json` | Porta `8084` em vez de `3000` (porta real da app) | SG-ECS configurado com porta `3000` |
| T3 | `config/routes/public.json` | Placeholder `${IGW_ID}` não resolvido | `aws_route` com `gateway_id` real via `module.internet_gateway` |
| T4 | `config/routes/private.json` | Placeholder `${NAT_GW_ID}` não resolvido | `aws_route` com `nat_gateway_id` real via `module.nat_gateway` |
| T5 | `infrastructure/main.tf` | `resource "vpc" {}` inválido; arquivo vazio | `main.tf` completo com 23 módulos |
| T6 | `infrastructure/variables.tf` | Arquivo vazio | Todas as variáveis declaradas |
| T7 | `infrastructure/outputs.tf` | Arquivo vazio | Outputs principais declarados |
| T8 | `infrastructure/terraform.tf` | Provider com `region` hardcoded fora do diretório correto | Removido; `versions.tf` com `region = var.region` |
| T9 | `modules/network/subnet/main.tf` | `map_public_ip_on_launch` declarado mas não aplicado | Adicionado ao recurso `aws_subnet.this` |
| T10 | `modules/network/vpc/main.tf` | `enable_dns_hostnames` e `enable_dns_support` ausentes | Declarados como `true` |
| T11 | `config/policies/alb_controller_policy.json` | Policy do EKS LB Controller — incompatível com ECS | Substituída por policies corretas para ECS (Execution + Task Role) |
| T12 | `modules/network/subnet/ouputs.tf` | Typo no nome do arquivo | Renomeado para `outputs.tf` |

---

## 5. Rodando localmente

```bash
cd application

# Sobe API + PostgreSQL (não precisa de nada na AWS)
docker compose up --build

# Testar
curl http://localhost:3000/
curl http://localhost:3000/health
curl http://localhost:3000/connect

# Parar
docker compose down -v
```

Variáveis de ambiente têm defaults no `docker-compose.yml`. Para sobrescrever, crie `application/.env`:

```bash
DB_PASSWORD=outra_senha
API_PORT=8080
```

---

## 6. Estrutura do repositório

```
simple-api/
├── application/
│   ├── src/index.js          # API: /, /health, /connect  |  pg.Pool  |  graceful shutdown
│   ├── Dockerfile            # multi-stage · USER node · ENTRYPOINT node · HEALTHCHECK
│   ├── .dockerignore
│   ├── docker-compose.yml    # API + PostgreSQL local
│   └── package.json
│
├── infrastructure/
│   ├── versions.tf           # provider AWS + backend S3
│   ├── main.tf               # composição dos módulos
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars      # valores do desafio — preencha github_org e tf_state_bucket
│   └── modules/
│       ├── ecr/
│       ├── ecs/              # cluster · task def · service · autoscaling
│       ├── rds/
│       ├── secrets-manager/
│       ├── iam-github-oidc/  # role OIDC para a pipeline
│       ├── monitoring/       # 9 alarmes CloudWatch + SNS
│       ├── network/
│       │   ├── vpc/  subnet/  internet-gateway/  nat-gateway/
│       │   ├── route/  route-table/  route-table-association/
│       │   ├── alb/  target-group/  listener/
│       └── security/
│           ├── security-group/  iam-role/  parameter-store/
│
├── .github/workflows/
│   ├── ci.yml           # lint + node --check + hadolint + terraform validate
│   ├── build-push.yml   # build Docker + push ECR (push na main)
│   ├── deploy.yml       # atualiza task definition + wait-for-stability
│   └── terraform.yml    # plan (PR) + apply (merge na main)
│
└── docs/
    └── disaster-recovery.md
```

---

## 7. Pré-requisitos para o deploy

- AWS CLI configurado com permissões suficientes
- Terraform >= 1.5
- Bucket S3 e tabela DynamoDB para o state (criar uma vez):

```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
BUCKET="simple-api-tfstate-${ACCOUNT}"

aws s3api create-bucket --bucket "$BUCKET" --region us-east-1
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

aws dynamodb create-table \
  --table-name simple-api-tfstate-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1
```

- OIDC Provider do GitHub (uma vez por conta):

```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

---

## 8. Provisionando a infraestrutura

```bash
cd infrastructure

# 1. Preencha terraform.tfvars com seu github_org e tf_state_bucket

# 2. Init com backend remoto
terraform init \
  -backend-config="bucket=simple-api-tfstate-${ACCOUNT}" \
  -backend-config="key=simple-api/terraform.tfstate" \
  -backend-config="region=us-east-1" \
  -backend-config="dynamodb_table=simple-api-tfstate-lock" \
  -backend-config="encrypt=true"

# 3. Plan (a senha do banco nunca vai no tfvars)
export TF_VAR_db_password="sua_senha_segura"
terraform plan

# 4. Apply
terraform apply

# 5. URLs e nomes após o apply
terraform output
```

Outputs relevantes:

| Output | Uso |
|--------|-----|
| `api_url` | URL pública — teste com `curl $(terraform output -raw api_url)/health` |
| `ecr_repository_url` | URL do ECR para o `docker push` |
| `github_actions_role_arn` | Configure como `AWS_ROLE_ARN` nos GitHub Secrets |

---

## 9. Pipeline CI/CD

### Fluxo automático

```
push na main (application/**)
  └─► build-push.yml
        ├── autentica na AWS via OIDC (sem Access Keys)
        ├── docker build --target release
        ├── push ECR com tag sha-<SHORT_SHA> e :latest
        └── salva URI como artefato
              └─► deploy.yml
                    ├── baixa task definition atual do ECS
                    ├── substitui a imagem pelo novo SHA
                    ├── registra nova revisão
                    └── wait-for-service-stability
                          ├── ✅ deploy concluído
                          └── ❌ circuit breaker reverte automaticamente
```

### GitHub Secrets necessários

| Secret | Valor |
|--------|-------|
| `AWS_ROLE_ARN` | Output `github_actions_role_arn` do Terraform |
| `DB_PASSWORD` | Senha do PostgreSQL |
| `TF_STATE_BUCKET` | Nome do bucket S3 |
| `TF_LOCK_TABLE` | `simple-api-tfstate-lock` |

### Terraform via PR

Qualquer alteração em `infrastructure/**` num PR executa `terraform plan` e posta o resultado como comentário. O apply só ocorre após merge na `main`.

---

## 10. Autoscaling

ECS Service Auto Scaling com **Target Tracking** em duas métricas:

| Configuração | Valor |
|-------------|-------|
| Mínimo de tasks | 1 |
| Máximo de tasks | 3 |
| Métrica principal | CPU — alvo 60% |
| Métrica complementar | Memória — alvo 70% |
| Scale-out cooldown | 60 s |
| Scale-in cooldown | 300 s |

**Como o roteamento acompanha o scaling:** o ALB usa Target Group do tipo `ip`. Quando o ECS Fargate adiciona uma nova task, ela registra seu IP diretamente no Target Group assim que o health check `GET /health` retornar HTTP 200. Não há configuração manual — o registro e o cancelamento são automáticos.

**Deployment circuit breaker:** se um deploy criar tasks que não ficam saudáveis dentro do grace period (60 s), o ECS reverte automaticamente para a task definition anterior.

---

## 11. Disaster Recovery

**Objetivos:** RPO ≤ 24h · RTO ≤ 4h

| Componente | Mecanismo | RPO | RTO |
|------------|-----------|-----|-----|
| Banco (RDS) | Backups automáticos 7 dias + PITR | ≤ 24h | 60–120 min |
| Aplicação (ECS) | Circuit breaker + substituição automática de tasks | 0 | < 2 min |
| Imagem Docker | Tags imutáveis por SHA no ECR (10 imagens retidas) | 0 | < 5 min |
| Infraestrutura | State S3 versionado + `terraform apply` | 0 (code) | 20–40 min |
| Secrets | Secrets Manager (recovery window configurável) | 0 (code) | < 5 min |

**Restaurar o banco após falha:**

```bash
# 1. Listar snapshots disponíveis
aws rds describe-db-snapshots \
  --db-instance-identifier simple-api-postgres \
  --query 'DBSnapshots[*].[DBSnapshotIdentifier,SnapshotCreateTime]'

# 2. Restaurar
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier simple-api-postgres-restored \
  --db-snapshot-identifier <snapshot-id> \
  --db-subnet-group-name simple-api-postgres-subnet-group \
  --vpc-security-group-ids <sg-rds-id>

# 3. Atualizar o secret com o novo endpoint
aws secretsmanager update-secret \
  --secret-id /simple-api/db \
  --secret-string '{"username":"simpleapi","password":"...","dbname":"simpleapi"}'

# 4. Novo deploy do ECS para reconectar
aws ecs update-service \
  --cluster simple-api-cluster \
  --service simple-api-service \
  --force-new-deployment
```

**Recriar em outra região:** altere `region` no `terraform.tfvars`, ajuste os CIDRs se necessário e reaplique. Toda a infraestrutura é recriada a partir do código.

**Multi-AZ RDS:** desabilitado por padrão (custo ~$12,50/mês a mais). Para habilitar, adicione `rds_multi_az = true` no `terraform.tfvars`. Com Multi-AZ o RTO cai para 1–2 minutos em caso de falha de AZ.

---

## 12. Decisões de arquitetura e trade-offs

### ALB em vez de API Gateway

O desafio cita API Gateway como **diferencial FinOps** — não como requisito. A arquitetura alvo definida no `infrastructure/README.md` usa ALB.

Para volumes baixos (< 1M req/mês), API Gateway HTTP API + VPC Link + NLB custaria ~$7,60/mês a mais do que o ALB sozinho. O benefício real do API Gateway aparece quando você precisa de throttling nativo, autenticação gerenciada, múltiplos backends ou caching — funcionalidades que estão fora do escopo desta API.

A integração com API Gateway pode ser adicionada colocando o ALB como interno e um NLB como backend do VPC Link, sem alterar o código da aplicação.

### NAT Gateway único

Um NAT em `us-east-1a` cobre as duas AZs do ECS para pull de imagem e chamadas à API AWS. Em produção com requisito de HA, o correto seria um NAT por AZ (~$32/mês cada) ou VPC Endpoints para ECR e Secrets Manager (elimina o NAT para tráfego AWS, mantendo o custo de endpoint por hora).

### RDS Single-AZ

Reduz o custo em ~$12,50/mês comparado ao Multi-AZ. Para o desafio é suficiente. O suporte a Multi-AZ está implementado — basta adicionar `rds_multi_az = true` no `terraform.tfvars`.

### `pg.Pool` em vez de `pg.Client`

O código original criava uma nova conexão TCP por request (`new Client()`). Substituído por pool com `max: 5` — adequado para uma task Fargate de 256 CPU / 512 MB, e abaixo do limite de ~87 conexões do `db.t4g.micro`.

### `ENTRYPOINT ["node"]` em vez de `CMD ["npm", "start"]`

`npm` como PID 1 não repassa SIGTERM ao Node.js. Com `ENTRYPOINT ["node"]`, o processo recebe o sinal diretamente e o handler `process.on('SIGTERM')` encerra conexões em aberto antes de sair.

---

## 13. Estimativa de custos

Ambiente do desafio (`us-east-1`, carga leve):

| Recurso | Especificação | Custo/mês |
|---------|--------------|-----------|
| ALB | 1 ALB + ~1 LCU | ~$17,00 |
| NAT Gateway | 1 NAT + ~5 GB dados | ~$36,00 |
| ECS Fargate | 1 task × 0,25 vCPU × 0,5 GB × 720h | ~$8,50 |
| RDS PostgreSQL | db.t4g.micro · 20 GB gp3 · Single-AZ | ~$12,50 |
| ECR | 1 GB armazenamento | ~$0,10 |
| Secrets Manager | 1 secret | ~$0,40 |
| CloudWatch Logs | 5 GB ingestão + alarmes | ~$3,50 |
| **Total** | | **~$78/mês** |

**Maior custo:** NAT Gateway (~46%). Para reduzir, as alternativas são VPC Endpoints para ECR/Secrets Manager (~$29/mês em endpoints, sem cobrança por GB) ou, apenas em dev, usar `assign_public_ip = true` nas tasks ECS (elimina o NAT, mas expõe os containers à internet).

---

## 14. Pendências conhecidas

| Item | Situação |
|------|----------|
| **HTTPS** | Listener em HTTP:80. Em produção, adicionar certificado ACM + listener HTTPS:443 |
| **Testes automatizados** | `npm test` retorna exit 0 sem testes reais. Implementar com Jest/Supertest |
| **Rotação automática de senha** | Configurar `aws_secretsmanager_secret_rotation` com Lambda gerenciada pela AWS |
| **Domínio customizado** | API exposta pelo DNS do ALB. Adicionar Route 53 + registro A alias |
| **Multi-AZ RDS** | Desabilitado por custo. Habilitar com `rds_multi_az = true` para HA real |
