<p align="center">
  <img src="https://media.licdn.com/dms/image/v2/D4D0BAQFqqkJoRRTbvg/company-logo_200_200/B4DZzUkmmOIwAI-/0/1773092891383/kxctecnologia_logo?e=2147483647&v=beta&t=ur-oxF2eamhQF4g4fDQjh6sy1lmH9W7pnOIrNAYOOzg" alt="KXC Tecnologia" width="120" />
</p>

# simple-api — Desafio Técnico KXC (Arquiteto de Cloud AWS)

API Node.js + Express conectada a PostgreSQL, em container, provisionada na AWS com Terraform e entregue por GitHub Actions.

> **Estado de referência deste documento:** 05/12/2026, `us-east-1`, conta com o ambiente provisionado e a pipeline verde.
> Tudo o que está descrito aqui como "existe" foi conferido no código ou na própria AWS. O que não existe está em
> [Pendências](#10-pendências-e-como-resolver).

## Sumário

1. [Escopo e cobertura do desafio](#1-escopo-e-cobertura-do-desafio)
2. [Arquitetura (item 5.1)](#2-arquitetura-item-51)
   - [2.1 Estrutura do Terraform](#21-estrutura-do-terraform)
3. [Decisões e trade-offs](#3-decisões-e-trade-offs)
4. [Inconsistências do projeto legado](#4-inconsistências-do-projeto-legado)
5. [Como executar](#5-como-executar)
6. [Pipeline CI/CD](#6-pipeline-cicd)
7. [Autoscaling (item 5.2)](#7-autoscaling-item-52)
8. [Disaster Recovery (item 5.3)](#8-disaster-recovery-item-53)
9. [Custos e segurança](#9-custos-e-segurança)
10. [Pendências e como resolver](#10-pendências-e-como-resolver)
11. [Validação realizada](#11-validação-realizada)

---

## 1. Escopo e cobertura do desafio

| Requisito do PDF | Situação | Onde |
|---|---|---|
| Containerização com Dockerfile otimizado | Atendido | `application/Dockerfile`: multi-stage, `node:22-alpine`, `npm ci --omit=dev`, `USER node`, `HEALTHCHECK`, `ENTRYPOINT ["node"]` |
| Infraestrutura 100% em Terraform | Atendido | `infrastructure/`: 5 stacks por domínio e 17 módulos reutilizáveis (ver [2.1](#21-estrutura-do-terraform)) |
| Pipeline de build e deploy automáticos | Atendido | `.github/workflows/pipeline.yml` |
| VPC nova e isolada | Atendido | VPC `10.100.0.0/16`, criada pelo Terraform |
| **Diferencial:** API Gateway no lugar do ALB (FinOps) | Atendido | API Gateway HTTP API, VPC Link e Cloud Map. O ALB foi removido |
| **Diferencial:** ECS gerenciado | Atendido | ECS Fargate |
| **Diferencial:** PostgreSQL no RDS | Atendido | RDS PostgreSQL 18, `db.t4g.micro`, criptografado |
| **Diferencial:** módulos Terraform | Atendido | `infrastructure/modules/*` (blocos reutilizáveis) e `infrastructure/stacks/*` (composição por domínio). Nenhum recurso solto na raiz |
| **Diferencial:** Least Privilege | Atendido, com uma exceção | Três roles separadas. As permissões da pipeline vêm do que ela de fato chamou (CloudTrail). A exceção é a policy gerenciada da execution role, listada em [9.2](#92-segurança) |
| 5.1 Diagrama e decisões | Atendido | [Seção 2](#2-arquitetura-item-51) e [3](#3-decisões-e-trade-offs) |
| 5.2 Autoscaling | Atendido e implementado | [Seção 7](#7-autoscaling-item-52). Não houve teste de carga |
| 5.3 Disaster Recovery | Atendido como plano | [Seção 8](#8-disaster-recovery-item-53) e [`docs/disaster-recovery.md`](docs/disaster-recovery.md). A parte entre regiões é proposta, não implementada |
| Documentar pendências e o que faltou | Atendido | [Seção 10](#10-pendências-e-como-resolver) |

---

## 2. Arquitetura (item 5.1)

### Diagrama

```mermaid
flowchart LR
    user(["Internet"])
    gha["GitHub Actions<br/>autentica por OIDC"]

    subgraph aws["AWS us-east-1"]
        apigw["API Gateway HTTP API<br/>HTTPS, rota default<br/>throttling 50 req/s, burst 100"]
        cm["Cloud Map<br/>simple-api.local<br/>registros SRV"]
        ecr["ECR"]
        svc["Secrets Manager<br/>CloudWatch Logs"]

        subgraph vpc["VPC 10.100.0.0/16"]
            igw["Internet Gateway"]

            subgraph pub["Subnets públicas: 10.100.1.0/24 (1a) e 10.100.2.0/24 (1b)"]
                nat["NAT Gateway<br/>somente na 1a"]
            end

            subgraph priv["Subnets privadas: 10.100.11.0/24 (1a) e 10.100.12.0/24 (1b)"]
                vpclink["VPC Link<br/>SG sg-vpc-link"]
                ecs["ECS Fargate<br/>simple-api, porta 3000<br/>SG sg-ecs"]
                rds[("RDS PostgreSQL<br/>porta 5432, TLS<br/>SG sg-rds")]
            end
        end
    end

    user -->|"HTTPS 443"| apigw
    apigw -->|"VPC Link"| vpclink
    apigw -.->|"DiscoverInstances"| cm
    vpclink -->|"TCP 3000"| ecs
    ecs -->|"TCP 5432"| rds
    ecs -.->|"registra IP e porta"| cm
    ecs -->|"HTTPS 443"| nat
    nat --> igw
    igw --> ecr
    igw --> svc
    gha -->|"push da imagem"| ecr
    gha -->|"nova task definition"| ecs
```

> **Diagrama editável (ícones oficiais da AWS):** [docs/arquitetura-aws.drawio](docs/arquitetura-aws.drawio).
> Abra em [app.diagrams.net](https://app.diagrams.net) (File → Open from → Device). O arquivo é XML do draw.io,
> com os 19 ícones da biblioteca AWS4 conferidos neste repositório.

### 2.1 Estrutura do Terraform

O código está organizado em três níveis, cada um em seu diretório:

```
infrastructure/
├── main.tf          # composição raiz: só liga os stacks e os módulos (159 linhas)
├── variables.tf  outputs.tf  versions.tf  backend.hcl  terraform.tfvars
├── stacks/          # composição por DOMÍNIO. Cada stack tem main.tf, variables.tf e outputs.tf
│   ├── network/     # VPC, subnets, IGW, NAT, route tables, rotas e Security Groups
│   ├── data/        # segredo do banco (Secrets Manager) e RDS
│   ├── iam/         # roles do ECS (execução e aplicação)
│   ├── compute/     # ECR, Cloud Map e ECS (com autoscaling)
│   └── edge/        # API Gateway e o log group dos access logs
└── modules/         # blocos REUTILIZÁVEIS, sem conhecimento do projeto
    ├── network/     # vpc, subnet, internet-gateway, nat-gateway, route-table, route-table-association, route
    ├── security/    # security-group, iam-role
    ├── ecr  ecs  rds  secrets-manager  service-discovery  api-gateway  monitoring  iam-github-oidc
```

Ordem de dependência: `network` → `data` → `iam` → `compute` → `edge`. `iam-github-oidc` e `monitoring` são chamados direto da raiz, porque um stack só com um módulo não acrescentaria nada.

**Regra de manutenção:** um `stack` decide *o que* existe e com quais valores (nomes, portas, regras de Security Group). Um `module` sabe *como* criar um tipo de recurso e não conhece o projeto. Para mudar uma regra de rede, abra `stacks/network/main.tf`; para mudar o ECS, `stacks/compute/main.tf`.
### Caminho da requisição, da internet ao banco

1. O cliente chama `https://<api-id>.execute-api.us-east-1.amazonaws.com/...`. O API Gateway termina o TLS e aplica o throttling (50 req/s, burst 100).
2. A rota `$default` usa uma integração `HTTP_PROXY` por **VPC Link**. As ENIs do VPC Link ficam nas duas subnets privadas.
3. A URI da integração é o **serviço do Cloud Map**. A cada chamada, o API Gateway consulta o Cloud Map (`DiscoverInstances`) e recebe o IP e a porta das tasks saudáveis.
4. O VPC Link entrega a requisição à task do ECS Fargate na porta 3000.
5. A task abre conexão TLS com o RDS na porta 5432. Os containers não têm IP público e o RDS não é acessível pela internet.
6. Para puxar a imagem do ECR, ler o segredo e enviar logs, a task sai por HTTPS 443 pelo NAT Gateway e pelo Internet Gateway.

### Onde ficam os Security Groups

| Security Group | Protege | Entrada | Saída |
|---|---|---|---|
| `simple-api-sg-vpc-link` | ENIs do VPC Link | nenhuma | TCP 3000 para `10.100.0.0/16` |
| `simple-api-sg-ecs` | Tasks do ECS | TCP 3000 **somente** do `sg-vpc-link` | TCP 5432 para `10.100.0.0/16`; TCP 443 e DNS (53 UDP/TCP) para `0.0.0.0/0` |
| `simple-api-sg-rds` | Instância RDS | TCP 5432 **somente** do `sg-ecs` | nenhuma |

O Security Group do ALB (`sg-alb`) foi removido junto com o ALB.

### Componentes

| Camada | Recurso | Detalhe |
|---|---|---|
| Entrada | API Gateway HTTP API | Stage `$default` com auto deploy, logs de acesso em `/aws/apigateway/simple-api` (7 dias) |
| Descoberta | Cloud Map | Namespace privado `simple-api.local`, registros **SRV** (a porta vai no registro) e health check customizado, atualizado pelo ECS |
| Computação | ECS Fargate | 0,25 vCPU e 512 MB por task, circuit breaker com rollback, health check do container em `/health` |
| Banco | RDS PostgreSQL 18 | `db.t4g.micro`, 20 GB gp3 (cresce até 40 GB), criptografia em repouso, **Single-AZ** na `us-east-1b`, TLS obrigatório (`rds.force_ssl = 1`) |
| Segredo | Secrets Manager | `/simple-api/db` com usuário, senha e nome do banco. A task lê só a senha, por `valueFrom` |
| Imagens | ECR | Scan no push, lifecycle de 10 imagens tagged e remoção de untagged após 7 dias |
| Observabilidade | CloudWatch e SNS | Logs com retenção de 7 dias e 6 alarmes: CPU e memória do ECS, **5xx do API Gateway** (cobre "nenhuma task saudável") e CPU, conexões e disco do RDS. O tópico SNS **ainda não tem assinante** (P1) |

---

## 3. Decisões e trade-offs

Três eixos: **custo**, **resiliência** e **complexidade**.

| Decisão | Por quê | O que se paga |
|---|---|---|
| **API Gateway HTTP API + VPC Link + Cloud Map no lugar do ALB** | Elimina o custo fixo do ALB (US$ 16 a US$ 22 por mês, como cita o PDF). O HTTP API cobra por requisição e o 1 milhão inicial costuma estar no Free Tier | Mais peças para operar (3 em vez de 1). Sem health check ativo como o do ALB: a saúde vem do ECS via Cloud Map. Sem WAF (HTTP API não suporta). Limite de 30 s por requisição. Exige registro **SRV**: com registro `A` o gateway não encontra a porta |
| **ECS Fargate** | Sem servidor para gerenciar, cobrança por task, encaixa em uma API pequena | Custo por vCPU maior que EC2. EKS custaria o plano de controle (cerca de US$ 73 por mês) sem benefício para uma API |
| **RDS Single-AZ `db.t4g.micro`** | Elegível ao Free Tier e metade do custo do Multi-AZ | Falha da AZ do banco derruba a API até a restauração. Detalhes e RTO em [8](#8-disaster-recovery-item-53) |
| **Um único NAT Gateway (na 1a)** | Cerca de US$ 33 por mês contra o dobro com um por AZ. VPC endpoints não compensam neste volume (4 endpoints de interface somam US$ 29 a US$ 58 por mês) | Ponto único de falha para a saída das tasks: se a 1a cair, tasks novas na 1b não puxam imagem nem leem o segredo |
| **1 task como mínimo do autoscaling** | Custo mínimo | Uma task só: uma falha causa indisponibilidade de 1 a 2 minutos até a substituta se registrar. Com mínimo 2 em AZs distintas, não |
| **Secrets Manager (US$ 0,40 por mês)** | Suporta rotação e auditoria | O Parameter Store SecureString seria gratuito. A rotação automática não está configurada |
| **Módulos reutilizáveis e stacks por domínio** | Cada pasta tem um assunto só, e o `main.tf` da raiz (159 linhas) apenas liga os stacks. Mudar o ECS não exige abrir o arquivo da rede | Um nível a mais de aninhamento (`module.compute.module.ecs`). Os endereços no state mudaram na reorganização. Foram preservados com blocos `moved` (aplicados e depois removidos): a infraestrutura não foi recriada, e os IDs de VPC, NAT, RDS, Cloud Map e API Gateway continuam os mesmos |
| **Terraform fora da pipeline** | Decisão do projeto: a pipeline cuida só do que muda a cada commit (imagem e deploy). Infra muda raramente e com revisão humana | Sem `plan` automático em PR: quem aplica precisa ter acesso à AWS e a senha do banco. O state fica no S3, versionado, criptografado e com lock no DynamoDB |
| **OIDC em vez de chaves de acesso** | Sem credencial de longa duração no GitHub | Exige o OIDC Provider na conta e o `sub` correto na trust policy (ver [5](#5-como-executar)) |

---

## 4. Inconsistências do projeto legado

O PDF pede para tratar o repositório como um sistema legado e identificar inconsistências propositais. Comparei cada arquivo do upstream
([SuporteKXC/simple-api](https://github.com/SuporteKXC/simple-api)) com este repositório. Dos 60 arquivos do upstream, 24 permanecem idênticos, 15 foram alterados e 21 foram removidos
(os módulos de ALB, o `parameter-store`, a pasta `config/`, `environments/` e o arquivo com erro de digitação, que ficaram sem uso depois das decisões de arquitetura).

| # | Onde (upstream) | Problema | Tratamento |
|---|---|---|---|
| 1 | `config/security_rules/rules-sg-alb.json` | Entrada em **8080**, que não casa com o listener HTTP 80 usado na composição, regra extra de 443 e saída `-1` (tudo) | Regras refeitas em `stacks/network`. O ALB depois saiu da arquitetura e o arquivo foi removido |
| 2 | `config/security_rules/rules-sg-ecs.json` | Porta **8084**, mas a aplicação escuta em **3000** (`API_PORT`). Placeholder `${ALB_SG_ID}` | SG do ECS com porta 3000, origem por referência de SG |
| 3 | `config/routes/public.json` e `private.json` | Placeholders `${IGW_ID}` e `${NAT_GW_ID}` que nenhum código resolve | Rotas criadas por `aws_route` apontando para as saídas dos módulos de IGW e NAT. Nenhum `.tf` lia esses JSONs, e eles foram removidos |
| 4 | `main.tf`, `variables.tf`, `outputs.tf` | Arquivos **vazios** (0 bytes) | Composição escrita do zero |
| 5 | `modules/network/subnet/main.tf` | `map_public_ip_on_launch` é declarada como variável e **nunca aplicada** | Atributo aplicado em `aws_subnet` |
| 6 | `modules/network/vpc/main.tf` | `enable_dns_support` e `enable_dns_hostnames` não definidos (hostnames fica desligado) | Ambos ligados. São exigidos se endpoints de VPC com DNS privado forem adicionados |
| 7 | `modules/network/subnet/ouputs.tf` | Nome do arquivo com erro de digitação | Renomeado para `outputs.tf` |
| 8 | `config/policies/alb_controller_policy.json` | Policy do **AWS Load Balancer Controller do EKS**, sem uso no ECS | Removida |
| 9 | `application/package.json` | `main` aponta para `index.js`, que não existe (o código está em `src/index.js`) | Corrigido, com scripts `test` e `lint` |
| 10 | `application/src/index.js` | Um `new Client()` por requisição e `client.end()` **só no caminho de sucesso**: em erro de query a conexão vaza. Sem tratamento de `SIGTERM`. Sem endpoint de saúde | `pg.Pool` (máx. 5), shutdown gracioso, `/health` sem dependência do banco |
| 11 | `environments/dev.tfvars`, `hml.tfvars`, `prod.tfvars` | Incompletos: com o `variables.tf` vazio, citam variáveis que ninguém declara (`environment`, `tags_*`, nomes de subnet) | Substituídos por um único `terraform.tfvars`. **Há um só ambiente**; multi-ambiente ficou fora do escopo |
| 12 | `infrastructure/README.md` e `modules/security/parameter-store` | Citam Parameter Store e uma raiz "a completar" | O módulo `parameter-store` nunca foi usado (o segredo está no Secrets Manager) e foi removido. **O README da pasta `infrastructure/` ainda é o texto do upstream e está desatualizado** (P11) |

**Defeito introduzido por mim e corrigido:** os alarmes de RDS usavam `aws_db_instance.this.id`, que é o ID de recurso (`db-7OF35…`), enquanto as métricas do CloudWatch usam o identificador `simple-api-postgres`. Resultado: 0 pontos de dado, dois alarmes em `ALARM` sem motivo real e dois que nunca disparariam. Agora usam o identificador (saída `db_instance_identifier`) e os 6 alarmes estão em `OK`.

---
## 5. Como executar

### 5.1 Localmente

```bash
cd application
npm ci && npm test                   # 14 testes
docker compose up --build            # API + PostgreSQL
curl http://localhost:3000/          # {"message":"API OK!", ...}
curl http://localhost:3000/health    # {"status":"healthy", ...}
curl http://localhost:3000/connect   # versão do PostgreSQL
docker compose down -v
```

O `docker-compose.yml` define `DB_SSL=false`, porque o PostgreSQL local não tem TLS (o RDS tem e exige). Veja as variáveis em [`application/README.md`](application/README.md).

> **Verificado e não verificado:** `npm test`, o build da imagem e a validação do `docker compose config` foram executados. O `docker compose up` **não foi executado**, porque o Docker Desktop da máquina usada não tem o backend de virtualização (WSL) habilitado. O caminho da conexão com o banco foi validado direto no RDS (ver [11](#11-validação-realizada)).

### 5.2 Pré-requisitos na AWS (uma vez por conta)

```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)

# Bucket do state (versionado, criptografado, sem acesso público) e tabela de lock
aws s3api create-bucket --bucket "simple-api-tfstate-${ACCOUNT}" --region us-east-1
aws s3api put-bucket-versioning --bucket "simple-api-tfstate-${ACCOUNT}" --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "simple-api-tfstate-${ACCOUNT}" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "simple-api-tfstate-${ACCOUNT}" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws dynamodb create-table --table-name simple-api-tfstate-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH --billing-mode PAY_PER_REQUEST --region us-east-1

# OIDC Provider do GitHub (global por conta)
aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com --client-id-list sts.amazonaws.com
```

### 5.3 Provisionar

O state fica no S3. O bloco `backend "s3" {}` está em `versions.tf` e os valores em `infrastructure/backend.hcl` (um arquivo por conta ou região; não tem segredos). Ajuste o `bucket` do `backend.hcl` para o da sua conta.

Preencha `infrastructure/terraform.tfvars`. **Atenção ao `sub` do OIDC:** repositórios criados depois de 15/07/2026 usam o formato imutável
`repo:<dono>@<id_dono>/<repo>@<id_repo>:ref:refs/heads/main`. Pegue os IDs em `https://api.github.com/repos/<dono>/<repo>` (`owner.id` e `id`) e informe:

```hcl
github_org     = "AllanChed"
github_repo    = "simple-api"
github_org_id  = "97426808"     # owner.id
github_repo_id = "1475966697"   # id do repositório
github_branch  = "main"
alert_email    = "voce@exemplo.com"   # quem recebe os alarmes (sem isso, ninguém é avisado)
```

Sem os IDs, o módulo gera o formato antigo (`repo:<dono>/<repo>:...`) e o login por OIDC falha com `Not authorized to perform sts:AssumeRoleWithWebIdentity`.

```bash
cd infrastructure
export TF_VAR_db_password='<senha forte>'            # nunca no tfvars; guarde em um cofre
terraform init "-backend-config=backend.hcl"          # aspas: o PowerShell separa o argumento no ponto
terraform plan
terraform apply
terraform output github_actions_role_arn              # usar como AWS_ROLE_ARN
terraform output api_gateway_url
```

> **Cuidado ao aplicar:** a senha digitada em `TF_VAR_db_password` vira a senha do RDS e do segredo. Rode `terraform plan` antes e **não aplique** se o plano citar `aws_db_instance` ou `secretsmanager_secret_version` sem que você queira trocar a senha.

Na primeira aplicação, o serviço ECS sobe com a imagem `placeholder:latest` e não fica saudável. Isso se resolve no primeiro deploy da pipeline (próxima seção).

---
## 6. Pipeline CI/CD

Arquivo único: `.github/workflows/pipeline.yml`. Dispara em **push na `main`** e em **PR para a `main`**.

```
ci  ─►  build-push  ─►  deploy          (build-push e deploy só rodam em push na main)
```

| Job | O que faz |
|---|---|
| `ci` | `npm ci`, `node --check src/index.js`, `npm test` (**14 testes** no Node 22) e `hadolint` no Dockerfile. Roda também em PR |
| `build-push` | Assume a role por OIDC, loga no ECR, faz o build do estágio `release` e publica `sha-<8 primeiros caracteres do commit>` e `latest`, com cache do GitHub Actions |
| `deploy` | Lê a task definition mais recente da família `simple-api-service`, troca a imagem pela do commit, registra a nova revisão e atualiza o serviço, esperando a estabilidade (`wait-for-service-stability`) |

**Secret necessário:** `AWS_ROLE_ARN`. Os demais secrets que existiram (`DB_PASSWORD`, `TF_STATE_BUCKET`, `TF_LOCK_TABLE`) não são mais usados e podem ser apagados.

**Rollback:** o circuit breaker do ECS reverte sozinho um deploy que não estabiliza. Para voltar manualmente a uma revisão anterior (não há `workflow_dispatch`):

```bash
aws ecs update-service --cluster simple-api-cluster --service simple-api-service \
  --task-definition simple-api-service:<revisão>
```

---

## 7. Autoscaling (item 5.2)

### Estratégia implementada

**ECS Service Auto Scaling com Target Tracking** (Application Auto Scaling), com duas políticas. Valores conferidos na AWS:

| Parâmetro | Valor |
|---|---|
| Mínimo e máximo de tasks | **1** e **3** |
| Política de CPU | `ECSServiceAverageCPUUtilization`, alvo **60%** |
| Política de memória | `ECSServiceAverageMemoryUtilization`, alvo **70%** |
| Cooldown de scale-out | **60 s** |
| Cooldown de scale-in | **300 s** |

**Thresholds:** no Target Tracking eles não são digitados. A AWS cria os alarmes do CloudWatch a partir do alvo. Comportamento documentado: o scale-out dispara quando a média passa do alvo por cerca de 3 minutos seguidos, e o scale-in só depois de cerca de 15 minutos abaixo do alvo, com uma margem. Com duas políticas, basta **uma** pedir scale-out para escalar, mas o scale-in exige que **ambas** concordem. Isso evita oscilação.

**Por que CPU e memória e não requisições por target:** `ALBRequestCountPerTarget` exige um ALB, que foi removido por custo. A API é leve e o gargalo previsível é CPU. A memória cobre vazamento ou crescimento do pool.

**Por que o teto é 3:** cada task usa até 5 conexões (`pg.Pool`), então 3 tasks usam até 15. O `db.t4g.micro` aceita bem mais que isso, e o alarme de conexões do RDS está em 60.

### Como o roteamento acompanha o scaling

1. O ECS inicia a task e, quando o container fica saudável, **registra o IP e a porta 3000 no Cloud Map** como um registro SRV.
2. O API Gateway chama `DiscoverInstances` e distribui as requisições entre as instâncias **saudáveis** que recebe. Nenhuma configuração manual é necessária.
3. No scale-in, o ECS **remove a instância do Cloud Map** e envia `SIGTERM` à task. A aplicação para de aceitar conexões, fecha o pool e sai (limite de 10 s).
4. Durante deploys, `minimumHealthyPercent = 100` e `maximumPercent = 200` fazem o serviço subir a task nova antes de derrubar a antiga.

### Limites reais

- **Não fiz teste de carga.** Os números acima são a configuração aplicada, não um comportamento medido.
- Com mínimo 1, a API fica fora do ar por 1 a 2 minutos se a única task falhar. Subir o mínimo para 2 (uma por AZ) elimina isso por cerca de US$ 9 por mês.
- O teto de `maximumPercent = 200` com `desired = 1` permite no máximo 2 tasks durante um deploy. Uma task antiga que sobra de um deploy interrompido bloqueia o deploy seguinte (aconteceu durante a troca do ALB pelo Cloud Map; foi resolvido parando a task órfã).

---

## 8. Disaster Recovery (item 5.3)

Plano completo, com procedimentos e checklist de teste, em **[`docs/disaster-recovery.md`](docs/disaster-recovery.md)**. Resumo:

| Cenário | RPO | RTO | Situação |
|---|---|---|---|
| Falha de task | 0 | 1 a 2 min | Implementado (ECS substitui a task) |
| Deploy ruim | 0 | alguns minutos | Implementado (circuit breaker com rollback) |
| Erro lógico no banco (`DROP`, dado corrompido) | poucos minutos | 30 a 60 min | Implementado (PITR por 7 dias) |
| Perda da AZ do banco (`us-east-1b`) | ~5 min | 45 a 90 min | Procedimento documentado, restauração manual |
| Perda da AZ `us-east-1a` (NAT e task) | 0 | 15 a 30 min | Exige recriar o NAT na 1b (manual) |
| Perda da região `us-east-1` | **não recuperável hoje** | 2 a 4 h | **Proposto:** replicar backups para `us-east-2` |
| Perda ou corrupção do state | 0 | minutos | Implementado (S3 versionado) |

Estimativas de RTO não foram medidas e precisam ser confirmadas em um exercício de DR. O RPO do banco se apoia no PITR: a AWS publica o `LatestRestorableTime`, que na consulta de 05/12/2026 estava a poucos minutos do horário atual.

**State do Terraform:** fica no S3 (versionado, criptografado, com lock no DynamoDB). Se um pply corromper o state, a versão anterior é recuperável pelo versionamento do bucket. O state continua contendo a senha do banco em texto claro, por isso o bucket não pode ser aberto.

**Recriar em outra região ou conta com o mesmo código:** é possível alterando `region`, as AZs e `project_name` (nomes de IAM são globais por conta). Os pontos que não são portáveis hoje estão listados em `docs/disaster-recovery.md`.

---

## 9. Custos e segurança

### 9.1 Custos

Estimativa mensal em `us-east-1`, com preços de lista e carga leve. Confirme no AWS Pricing Calculator antes de usar como orçamento.

| Recurso | Custo aproximado | Free Tier |
|---|---|---|
| NAT Gateway | US$ 33 mais US$ 0,045 por GB | Não |
| ECS Fargate (1 task, 0,25 vCPU, 0,5 GB) | US$ 9 | Não |
| RDS `db.t4g.micro` e 20 GB gp3 | US$ 14 | Sim (conforme o plano da conta) |
| API Gateway HTTP API | US$ 1 por milhão de requisições | Sim (1 milhão inicial, conforme o plano da conta) |
| Cloud Map, Secrets Manager, CloudWatch, ECR | US$ 3 a 5 | Parcial |
| **Total sem Free Tier** | **cerca de US$ 60** | |
| **Total com Free Tier aplicável** | **cerca de US$ 45** | |

O ALB custaria mais US$ 16 a US$ 22 por mês. O que resta de custo fixo é o **NAT Gateway**, que o Free Tier não cobre. Alternativas e por que não foram adotadas estão em [3](#3-decisões-e-trade-offs).

### 9.2 Segurança

| Controle | Estado |
|---|---|
| Containers sem IP público, RDS fora da internet | Sim |
| SGs por referência (`sg-ecs` só aceita o `sg-vpc-link`; `sg-rds` só aceita o `sg-ecs`) | Sim |
| RDS criptografado, TLS obrigatório, `publicly_accessible = false` | Sim |
| Senha só no Secrets Manager e em `TF_VAR_db_password`, nunca no Git | Sim. A varredura do histórico (36 commits, todas as branches) não achou credenciais |
| Role da pipeline por OIDC, restrita ao repositório **e à branch `main`** | Sim |
| Role da pipeline: 11 ações, `UpdateService` e `DescribeServices` **só no serviço `simple-api-service`**, `PassRole` só para `ecs-tasks`, **sem acesso ao state** (S3 e DynamoDB) | Sim. Permissões derivadas de 728 eventos do CloudTrail e testadas com o simulador do IAM (25 de 25 casos) |
| Roles do ECS: trust policy com `aws:SourceAccount` e `aws:SourceArn` (confused deputy) | Sim |
| Task role sem permissões, execution role com `GetSecretValue` em **um** segredo | Sim |
| Imagem sem root, scan de vulnerabilidade no push ao ECR | Sim |
| **Exceções ao Least Privilege** | (1) A execution role usa a policy gerenciada AmazonECSTaskExecutionRolePolicy, que libera ações de ECR e de logs em Resource: * (a pendência P12 troca por uma policy própria). (2) ecr:GetAuthorizationToken, ecs:RegisterTaskDefinition e ecs:DescribeTaskDefinition estão em * porque a AWS não permite restringi-las por recurso. (3) Quem consegue fazer push na main consegue publicar e implantar qualquer imagem: é inerente a um CD, e a branch deveria ter proteção |
| API Gateway sem autenticação | A API é pública por definição do desafio. Sem WAF (HTTP API não suporta). CORS `*` |
| TLS do banco | Ligado e exigido pelo RDS. **A validação do certificado existe e foi testada contra o RDS real**, mas está desligada por padrão (`DB_SSL_CA_FILE`). Ligá-la em produção é a pendência P3 |

---

## 10. Pendências e como resolver

Ordenadas por impacto. O que já foi corrigido (state remoto, alarmes, TLS configurável, testes e limpeza dos resíduos do ALB) saiu desta lista e está em [4](#4-inconsistências-do-projeto-legado) e [11](#11-validação-realizada).

| # | Pendência | Impacto | Como resolver |
|---|---|---|---|
| P1 | **Ninguém é avisado dos alarmes.** O tópico SNS `simple-api-alerts` existe, mas não tem assinante (`alert_email` não está definido) | Os 6 alarmes mudam de estado em silêncio. A detecção depende de alguém olhar o console | Definir `alert_email` no `terraform.tfvars`, aplicar e confirmar o e-mail de inscrição do SNS |
| P2 | **Sem DR entre regiões.** Nenhuma cópia de backup ou de imagem sai de `us-east-1` | Falha regional perde todos os dados | `aws_db_instance_automated_backups_replication` e `aws_ecr_replication_configuration` para `us-east-2` (esboço em [`docs/disaster-recovery.md`](docs/disaster-recovery.md)) |
| P3 | **Validação do certificado do banco desligada em produção.** O código e o bundle de CAs existem e foram testados no RDS real, mas a variável `DB_SSL_CA_FILE` não está na task definition | A conexão é cifrada, mas não autentica o servidor (um MITM dentro da VPC passaria) | Adicionar `DB_SSL_CA_FILE=/app/src/certs/rds-global-bundle.pem` às variáveis do módulo ECS e fazer um deploy. Revisar o bundle quando a AWS rotacionar a CA |
| P4 | **Versão do PostgreSQL não fixada** (`engine_version` está comentado). Está em 18.3. O módulo RDS não aceita `snapshot_identifier` nem expõe `multi_az` | Recriar o banco pode trazer outra versão. Não dá restaurar um snapshot pelo próprio Terraform | Fixar a versão e adicionar `snapshot_identifier` e `multi_az` ao módulo |
| P5 | **Resiliência no mínimo:** 1 task, 1 NAT, RDS Single-AZ | Cada um é um ponto único de falha | `autoscaling_min_capacity = 2`, um NAT por AZ, `multi_az = true`. Cada passo custa dinheiro; decidir pelo valor do SLA |
| P6 | **Pipeline:** sem `concurrency`, região e nomes fixos no arquivo, sem `workflow_dispatch`, Terraform fora dela | Deploys sobrepostos, difícil reaproveitar em outra região, rollback só pela CLI | `concurrency: group: deploy`, mover região e nomes para `vars` do repositório, adicionar `workflow_dispatch` com a revisão a restaurar |
| P7 | **A API não trata o evento `error` do pool.** Uma conexão ociosa que cai pode derrubar o processo | O ECS recria a task, mas há uma interrupção curta, por exemplo depois de restaurar o banco | `pool.on('error', ...)` registrando o erro sem encerrar o processo |
| P8 | **Endurecer para produção:** `recovery_window_in_days = 0` no segredo, `skip_final_snapshot = true`, `deletion_protection = false`, tags de ECR `MUTABLE` (e `latest` móvel) | Exclusão acidental é definitiva | Janela de 7 dias, snapshot final, proteção contra exclusão, tags imutáveis (e deixar de publicar `latest`) |
| P9 | **Domínio e autenticação:** sem domínio próprio, certificado ACM nem autorizador na API | URL padrão do API Gateway, sem controle de acesso | Domínio customizado com ACM e Route 53. JWT ou IAM authorizer se a API deixar de ser pública |
| P10 | **Rotação da senha do banco** não está configurada | Senha estática | `aws_secretsmanager_secret_rotation` com a Lambda gerenciada para PostgreSQL |
| P11 | **`infrastructure/README.md` está desatualizado.** É o texto do desafio original: fala de ALB, `main.tf` vazio e `environments/` | Contradiz o código | Substituir por uma página curta que aponte para este README |
| P12 | **A execution role usa a policy gerenciada da AWS**, com ECR e logs em Resource: *. Não há como editá-la, só substituí-la | A role consegue ler imagens de qualquer repositório ECR da conta e escrever em qualquer log group | Trocar por uma policy própria: ecr:BatchGetImage, GetDownloadUrlForLayer e BatchCheckLayerAvailability no repositório simple-api, GetAuthorizationToken em * e logs:CreateLogStream e PutLogEvents no log group /ecs/simple-api-service. Validar com uma task avulsa |
| P13 | **Backend com parâmetro obsoleto:** `dynamodb_table` gera aviso no Terraform atual, que recomenda `use_lockfile`. E `docker compose up` não foi executado (falta o WSL no Docker Desktop da máquina de teste) | O aviso não quebra nada hoje. O compose foi validado só por `docker compose config` | Migrar para `use_lockfile` ao exigir Terraform 1.10 ou mais novo. Habilitar o WSL e executar o compose |
| P14 | **Secrets antigos no GitHub** (`DB_PASSWORD`, `TF_STATE_BUCKET`, `TF_LOCK_TABLE`) não são mais usados pela pipeline | Segredo guardado sem necessidade | Apagar em Settings, Secrets and variables, Actions |

---

## 11. Validação realizada

Evidências desta revisão (05/12/2026). A coluna "Onde" diz de onde veio cada resultado.

| Área | O que foi verificado | Resultado | Onde |
|---|---|---|---|
| Aplicação | `node --check` e `npm ci` em cópia limpa | OK | Local (Node 26) |
| Aplicação | `npm test`: 14 testes (9 de TLS, 5 de fumaça da API) | 14 passam | Local e no CI (Node 22) |
| Aplicação | Testes detectam defeito: 3 alterações propositais no `db-config.js` | As 3 foram detectadas | Local |
| Imagem | `docker build --target release` | OK. Usuário `node`, `ENTRYPOINT node`, healthcheck, bundle de CAs idêntico ao do repositório, sem a pasta `test/` | Local |
| Terraform | `fmt`, `validate` e `plan` antes do apply | Diferenças exatamente as esperadas (alarmes e `sg_alb`). Não tocou ECS, API Gateway, VPC, IAM nem ECR | Local |
| Terraform | `plan` depois do apply | Sem drift | Local |
| State | Migração para o S3 | 62 instâncias, recursos e saídas idênticos ao backup. Objeto criptografado e versionado | Local e AWS |
| Alarmes | Estado depois do apply | Os 6 em `OK`, os de RDS com a dimensão `simple-api-postgres` | AWS |
| Pipeline | Run 20 | `ci`, `build-push` e `deploy` com sucesso | GitHub Actions |
| Produção | Revisão `:12`, imagem `sha-2984f0a6`, 1 task `HEALTHY`, 1 instância `HEALTHY` no Cloud Map | OK | AWS |
| Produção | `GET /`, `/health` e `/connect` pelo API Gateway | 200 nos três. `/connect` devolve `PostgreSQL 18.3` | Internet |
| TLS | Validação do certificado contra o RDS real, em task avulsa dentro da VPC | **Com o bundle do RDS: conectou.** Com um bundle de CAs públicas: falhou com `SELF_SIGNED_CERT_IN_CHAIN`, como deveria | AWS |
| IAM | Policy da pipeline contra o simulador do IAM | 25 de 25: as 13 ações necessárias permitidas e 12 indevidas negadas (ler e apagar o state, outro serviço ECS, outro repositório ECR, `PassRole` para outro serviço) | AWS |
| IAM | Execution role com a trust policy nova, em task avulsa | O ECS assumiu a role, puxou a imagem, injetou o segredo e a task conectou ao banco | AWS |
| IAM | Run 21 da pipeline com a role enxuta | Verde. O CloudTrail registrou as mesmas 11 ações e **0 chamadas negadas**. Produção na revisão `:13` | GitHub Actions e AWS |

**Não foi testado:** `docker run` e `docker compose up` (sem WSL), o autoscaling sob carga, uma restauração real do RDS, o failover e a recriação em outra região. Os RTOs do plano de DR continuam sendo estimativas.