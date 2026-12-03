# Estratégia de Disaster Recovery — simple-api

## Objetivos

| Métrica | Alvo | Mecanismo principal |
|---------|------|---------------------|
| **RPO** (Recovery Point Objective) | ≤ 24 horas | Backups automáticos do RDS com retenção de 7 dias |
| **RTO** (Recovery Time Objective) | ≤ 4 horas | Recriação via Terraform + redeploy via pipeline |

> **Aviso:** estes objetivos são alcançáveis com os procedimentos documentados abaixo, **desde que** o state Terraform esteja íntegro no S3, as credenciais estejam disponíveis no Secrets Manager e a pipeline CI/CD esteja operacional. Nenhum teste de DR substitui um exercício real de recuperação — recomenda-se um DR drill semestral.

---

## Componentes e mecanismos de proteção

### 1. Banco de dados — RDS PostgreSQL

| Mecanismo | Configuração | Cobertura |
|-----------|-------------|-----------|
| Backups automáticos | `backup_retention_period = 7` dias | RPO ≤ 24h (backup diário) + point-in-time até 5 min |
| Janela de backup | `03:00–04:00 UTC` | Fora do horário de pico |
| `copy_tags_to_snapshot = true` | Habilitado | Rastreabilidade dos snapshots |
| `delete_automated_backups = false` | Habilitado | Backups não são deletados junto com a instância |
| `storage_encrypted = true` | Habilitado | Criptografia em repouso (AES-256) |
| Multi-AZ | `false` por padrão (configurável) | Failover automático em prod se habilitado |
| Snapshot final | `skip_final_snapshot = false` em prod | Snapshot preservado antes de qualquer `destroy` |

**Point-in-time recovery (PITR):**
O RDS com `backup_retention_period >= 1` habilita automaticamente o PITR, permitindo restaurar para qualquer segundo dentro da janela de retenção. Isso reduz o RPO efetivo para ~5 minutos para falhas ocorridas após o último backup de transaction log.

**Procedimento de restauração do banco:**

```bash
# 1. Identificar o snapshot ou ponto no tempo desejado
aws rds describe-db-snapshots \
  --db-instance-identifier simple-api-dev-postgres \
  --query 'DBSnapshots[*].[DBSnapshotIdentifier,SnapshotCreateTime]'

# 2. Restaurar para nova instância (não sobrescreve a original)
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier simple-api-dev-postgres-restored \
  --db-snapshot-identifier <snapshot-id> \
  --db-subnet-group-name simple-api-dev-postgres-subnet-group \
  --vpc-security-group-ids <sg-rds-id>

# 3. Aguardar disponibilidade (~10-15 min)
aws rds wait db-instance-available \
  --db-instance-identifier simple-api-dev-postgres-restored

# 4. Atualizar DB_HOST no Secrets Manager com o novo endpoint
aws secretsmanager update-secret \
  --secret-id /simple-api/dev/db \
  --secret-string '{"username":"simpleapi","password":"...","dbname":"simpleapi"}'

# 5. Forçar novo deploy do ECS para reconectar ao banco restaurado
aws ecs update-service \
  --cluster simple-api-dev-cluster \
  --service simple-api-dev-service \
  --force-new-deployment
```

---

### 2. Imagens Docker — Amazon ECR

| Mecanismo | Configuração | Cobertura |
|-----------|-------------|-----------|
| Versionamento por commit | Tag `sha-<SHORT_SHA>` | Cada deploy rastreado ao commit exato |
| Retenção de imagens | 10 imagens tagged (dev) / 20 (prod) | Rollback para versões anteriores sem rebuild |
| `scan_on_push = true` | Habilitado | Vulnerabilidades detectadas antes do deploy |
| `image_tag_mutability = IMMUTABLE` | Prod | Imagens não podem ser sobrescritas acidentalmente |

**Procedimento de rollback de imagem:**

```bash
# Listar as últimas imagens disponíveis
aws ecr list-images \
  --repository-name simple-api-dev \
  --filter tagStatus=TAGGED \
  --query 'imageIds[*].imageTag'

# Forçar deploy com uma tag anterior
aws ecs update-service \
  --cluster simple-api-dev-cluster \
  --service simple-api-dev-service \
  --task-definition simple-api-dev-service:<revisao-anterior>
```

---

### 3. Infraestrutura — Terraform

| Mecanismo | Configuração | Cobertura |
|-----------|-------------|-----------|
| State remoto | S3 com versionamento | Histórico de cada `apply`; recuperação de state corrompido |
| Locking | DynamoDB | Previne aplicações concorrentes que corrompem o state |
| Criptografia do state | `encrypt = true` | State não expõe credenciais em texto simples |
| Código versionado no Git | Todos os módulos | Recriação completa a partir de qualquer commit |

**Procedimento de recriação completa da infraestrutura:**

```bash
# Em uma nova conta ou nova região — altere apenas as variáveis
cd infrastructure

# 1. Inicializar com backend do novo ambiente
terraform init \
  -backend-config="bucket=simple-api-tfstate-<NEW_ACCOUNT_ID>" \
  -backend-config="key=simple-api/prod/terraform.tfstate" \
  -backend-config="region=us-east-2" \     # nova região
  -backend-config="dynamodb_table=simple-api-tfstate-lock" \
  -backend-config="encrypt=true"

# 2. Planejar com o tfvars do ambiente
terraform plan \
  -var-file="environments/prod.tfvars" \
  -var="region=us-east-2" \
  -var="db_password=$DB_PASSWORD"

# 3. Aplicar
terraform apply -var-file="environments/prod.tfvars" \
  -var="region=us-east-2" \
  -var="db_password=$DB_PASSWORD"
```

**Tempo estimado de recriação:** 15–25 minutos (RDS é o componente mais lento: ~10 min).

---

### 4. Secrets e configurações — AWS Secrets Manager

| Mecanismo | Cobertura |
|-----------|-----------|
| `recovery_window_in_days = 0` (dev) / `7` (prod) | Proteção contra deleção acidental em prod |
| Secrets referenciados por ARN no ECS | Nova task definition aponta para o secret correto automaticamente |
| Rotação manual | Atualizar o secret + forçar novo deploy do ECS |

**Procedimento de recuperação de secret deletado (prod):**

```bash
# Secrets com recovery_window > 0 podem ser restaurados dentro da janela
aws secretsmanager restore-secret \
  --secret-id /simple-api/prod/db
```

---

### 5. Aplicação — ECS Fargate

| Mecanismo | Configuração | Cobertura |
|-----------|-------------|-----------|
| `deployment_circuit_breaker` | `enable=true, rollback=true` | Rollback automático se novo deploy falhar |
| `health_check_grace_period_seconds = 60` | Habilitado | Tasks têm tempo para iniciar antes de serem consideradas unhealthy |
| Autoscaling min_capacity ≥ 1 | Configurado | Pelo menos 1 task sempre em execução |
| `desired_count = 2` em prod | Configurado | HA dentro da mesma região |

---

## Avaliação de Multi-AZ

### RDS Multi-AZ

| Item | Single-AZ (padrão) | Multi-AZ |
|------|--------------------|----------|
| Custo | ~$12,50/mês (db.t4g.micro) | ~$25,00/mês (dobra) |
| Failover automático | Não | Sim (60–120 s) |
| RPO em falha de AZ | Restaurar backup (horas) | ~0 (réplica síncrona) |
| RTO em falha de AZ | ≥ 1 hora | 1–2 minutos |
| Recomendação | dev / hml | prod |

**Decisão:** Multi-AZ está disponível via `rds_multi_az = true` no `.tfvars`. O custo adicional de ~$12,50/mês em prod é justificado pelo RTO de 1–2 minutos vs. ≥ 1 hora com restauração de backup. Para o ambiente de dev do desafio, Single-AZ é suficiente e economiza custo.

---

## Cenários de falha e procedimentos

| Cenário | Detecção | Procedimento | RTO estimado |
|---------|----------|--------------|-------------|
| Task ECS falha | ALB health check + alarme `ecs-running-tasks-low` | ECS substitui automaticamente | < 2 min |
| Deploy com falha | Circuit breaker + alarme `alb-5xx-high` | Rollback automático pelo ECS | < 5 min |
| Falha de AZ (ECS) | CloudWatch + alarme unhealthy hosts | Tasks redistribuídas pelo Fargate | < 5 min |
| Corrupção do banco | Alarme `rds-connections-high` / erro 500 | Restaurar snapshot + atualizar secret | 30–60 min |
| Falha de AZ (RDS Single-AZ) | CloudWatch + erro 500 na API | Restaurar snapshot em nova AZ | 60–120 min |
| Falha de AZ (RDS Multi-AZ) | CloudWatch | Failover automático | 1–2 min |
| Conta AWS comprometida | CloudTrail + billing alert | Revogar credenciais + recriar infra via Terraform | 2–4 horas |
| Deleção acidental da infra | CloudTrail | `terraform apply` a partir do state + restaurar RDS | 20–40 min |

---

## Configuração do backend Terraform (pré-requisito)

O bucket S3 e a tabela DynamoDB **não são criados pelo Terraform da aplicação** (bootstrap problem: o state do Terraform não pode estar no recurso que o Terraform está criando). Crie-os manualmente uma única vez:

```bash
# Bucket S3 com versionamento e criptografia
aws s3api create-bucket \
  --bucket simple-api-tfstate-$(aws sts get-caller-identity --query Account --output text) \
  --region us-east-1

aws s3api put-bucket-versioning \
  --bucket simple-api-tfstate-<ACCOUNT_ID> \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket simple-api-tfstate-<ACCOUNT_ID> \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

aws s3api put-public-access-block \
  --bucket simple-api-tfstate-<ACCOUNT_ID> \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Tabela DynamoDB para locking
aws dynamodb create-table \
  --table-name simple-api-tfstate-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1
```

---

## Checklist de DR drill (semestral recomendado)

```
[ ] Restaurar RDS a partir de snapshot em ambiente de teste
[ ] Validar que a API conecta ao banco restaurado (/connect retorna 200)
[ ] Executar terraform apply em região alternativa (us-east-2)
[ ] Validar que a pipeline CI/CD funciona após a recriação
[ ] Testar rollback de imagem para versão anterior via workflow_dispatch
[ ] Confirmar que alarmes CloudWatch disparam corretamente (injetar falha sintética)
[ ] Validar que secrets podem ser recuperados após deleção (ambiente prod)
[ ] Medir RTO real e comparar com objetivo de 4 horas
```
