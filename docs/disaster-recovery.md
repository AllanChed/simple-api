# Plano de Disaster Recovery — simple-api

Item 5.3 do desafio. A ideia é uma estratégia inicial, clara e justificada, não uma solução enterprise.

> **Estado de referência:** 05/12/2026, `us-east-1`. Cada afirmação sobre o que "existe" foi conferida no código ou na AWS.
> O que não existe está marcado como **Proposto**. As estimativas de RTO **não foram medidas**: confirme-as no exercício de DR (seção 9).

## 1. Estratégia em uma frase

**Backup e restauração** (a opção mais barata da escala de DR): o banco tem backup contínuo com recuperação a qualquer ponto dos últimos 7 dias, a aplicação é descartável e recriada pelo Terraform e pela pipeline, e a saída de `us-east-1` depende de uma peça que ainda **não** está implementada (replicação de backups).

Por que não algo mais caro (pilot light ou warm standby): a API é pequena, aceita alguns minutos de indisponibilidade e o orçamento é de Free Tier. Manter uma segunda região ativa custaria mais que a própria aplicação.

## 2. Objetivos de RPO e RTO

| Cenário | RPO hoje | RTO hoje | RPO alvo | RTO alvo | Como chegar ao alvo |
|---|---|---|---|---|---|
| Falha de task | 0 | 1 a 2 min | 0 | 1 a 2 min | Já atende |
| Deploy ruim | 0 | alguns min | 0 | alguns min | Já atende (circuit breaker) |
| Erro lógico no banco (`DROP`, dado errado) | poucos min | 30 a 60 min | poucos min | 30 a 60 min | Já atende (PITR) |
| Perda da AZ do banco (`us-east-1b`) | ~5 min | 45 a 90 min | 0 | 2 a 5 min | **Multi-AZ** (custo do RDS dobra) |
| Perda da AZ `us-east-1a` (NAT e task) | 0 | 15 a 30 min | 0 | 2 a 5 min | NAT por AZ e mínimo de 2 tasks |
| Perda da região `us-east-1` | **todo o dado** | n/a | ≤ 15 min | ≤ 4 h | Replicação de backups e de imagens (seção 7) |
| Perda ou corrupção do state do Terraform | 0 | minutos | 0 | minutos | Já atende (S3 versionado) |

O RTO exclui o tempo de decisão e de acionamento humano. O RPO do banco depende do PITR: a AWS expõe o `LatestRestorableTime`, que na consulta de 05/12/2026 estava a poucos minutos do relógio.

## 3. O que existe hoje

Conferido na AWS em 05/12/2026:

| Item | Valor |
|---|---|
| Instância RDS | `simple-api-postgres`, PostgreSQL 18.3, `db.t4g.micro`, **Single-AZ em `us-east-1b`** |
| Backups automáticos | Retenção de **7 dias**, janela 03:00 a 04:00 UTC. Há snapshots automáticos diários (por exemplo `rds:simple-api-postgres-2026-12-05-03-49`) |
| Recuperação em ponto no tempo (PITR) | Ativa. A janela de restauração ia de 04/12 23:49 UTC até o horário da consulta |
| Backups após exclusão da instância | **Mantidos** (`delete_automated_backups = false`). Existe um conjunto com status `retained` de uma instância anterior |
| Criptografia | Em repouso (KMS) e em trânsito (`rds.force_ssl = 1`) |
| Proteção contra exclusão | **Desligada** (`deletion_protection = false`) |
| Snapshot final ao destruir | **Desligado** (`skip_final_snapshot = true`) |
| Segredo da senha | `/simple-api/db`, criado com `recovery_window_in_days = 0` (exclusão imediata e definitiva) |
| Imagens | ECR com 10 tags retidas. Tags `sha-<commit>` e `latest`, **mutáveis** |
| Task definitions | Cada deploy registra uma nova revisão da família `simple-api-service`: serve de histórico para rollback |
| Código | Git. A infraestrutura inteira sai do Terraform |
| **State do Terraform** | No **S3** (simple-api-tfstate-<conta>, chave simple-api/terraform.tfstate), com versionamento, criptografia AES256, bloqueio de acesso público e lock na tabela DynamoDB simple-api-tfstate-lock. Configuração em infrastructure/backend.hcl |

## 4. Detecção

Seis alarmes do CloudWatch, todos em `OK` na validação de 05/12/2026:

| Alarme | Sinal | Detecta |
|---|---|---|
| `apigw-5xx-high` | Mais de 5 respostas 5xx por minuto, por 2 minutos | **A API caiu**: sem task saudável no Cloud Map o API Gateway responde 503. Cobre falha de task, banco e rede |
| `ecs-cpu-high`, `ecs-memory-high` | Média acima de 85% | Carga, não falha |
| `rds-cpu-high` | CPU acima de 80% | Carga no banco |
| `rds-connections-high` | Mais de 60 conexões | Esgotamento do pool |
| `rds-storage-low` | Menos de 2 GB livres | Disco cheio. Sem dados é tratado como violação: se o RDS parar de publicar métrica, provavelmente caiu |

O alarme `ecs-running-tasks-low` só é criado se o Container Insights estiver ligado (desligado por custo). O `apigw-5xx-high` o substitui sem custo.

> **Ninguém é avisado hoje.** O tópico SNS `simple-api-alerts` não tem assinante, porque `alert_email` não está definido (pendência P1 do README). Os alarmes mudam de estado, mas a notificação não chega a ninguém. Até corrigir, a verificação confiável é externa: `GET /health` e `GET /connect` pela URL do API Gateway.

Quando o banco cai, o `apigw-5xx-high` dispara por causa do `/connect`, mas **só se houver tráfego** nessa rota. O `/health` não depende do banco e continua em 200.
## 5. Procedimentos

Variáveis usadas abaixo:

```bash
export AWS_REGION=us-east-1
CLUSTER=simple-api-cluster
SERVICE=simple-api-service
DB=simple-api-postgres
```

### 5.1 Falha de task ou deploy ruim

Nada a fazer: o ECS substitui a task e o circuit breaker reverte um deploy que não estabiliza. Para voltar à mão a uma revisão anterior:

```bash
aws ecs list-task-definitions --family-prefix simple-api-service --sort DESC --max-items 5
aws ecs update-service --cluster $CLUSTER --service $SERVICE --task-definition simple-api-service:<revisão>
```

Uma task antiga que sobra de um deploy interrompido pode **travar** o próximo (o teto é 2 tasks). Se um deploy não anda e não há erro, liste as tasks e pare a que não está registrada no Cloud Map:

```bash
aws ecs list-tasks --cluster $CLUSTER --service-name $SERVICE
aws servicediscovery discover-instances --namespace-name simple-api.local --service-name simple-api --health-status ALL
aws ecs stop-task --cluster $CLUSTER --task <id-da-task-órfã>
```

### 5.2 Banco: erro lógico ou instância perdida

**Decisão-chave: restaurar com o mesmo identificador.** O endpoint do RDS é derivado do identificador, então o `DB_HOST` (variável da task definition) **não muda**. Isso evita registrar uma nova task definition no meio do incidente. Confirme no passo 4.

A senha também **não muda**: a instância restaurada herda a senha original, que é a do segredo `/simple-api/db`.

```bash
# 1. Liberar o identificador (se a instância ainda existe, mesmo corrompida).
#    A API perde o banco a partir daqui.
aws rds modify-db-instance --db-instance-identifier $DB \
  --new-db-instance-identifier ${DB}-old --apply-immediately
aws rds wait db-instance-available --db-instance-identifier ${DB}-old

# 2. Restaurar a um ponto no tempo (UTC), de preferência pouco antes do erro.
SGRDS=$(aws ec2 describe-security-groups --filters Name=group-name,Values=simple-api-sg-rds \
  --query 'SecurityGroups[0].GroupId' --output text)
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier ${DB}-old \
  --target-db-instance-identifier $DB \
  --restore-time 2026-12-05T20:00:00Z \
  --db-subnet-group-name simple-api-postgres-subnet-group \
  --vpc-security-group-ids $SGRDS \
  --db-instance-class db.t4g.micro --no-multi-az --no-publicly-accessible
aws rds wait db-instance-available --db-instance-identifier $DB

# 3. Ajustes que a restauração não herda: reaplicar a retenção de backup.
aws rds modify-db-instance --db-instance-identifier $DB --backup-retention-period 7 --apply-immediately

# 4. Conferir o endpoint e reconectar a aplicação.
aws rds describe-db-instances --db-instance-identifier $DB --query 'DBInstances[0].Endpoint.Address' --output text
aws ecs update-service --cluster $CLUSTER --service $SERVICE --force-new-deployment

# 5. Validar.
curl https://<api-id>.execute-api.us-east-1.amazonaws.com/connect
```

**Se a instância original não existe mais** (AZ perdida, exclusão acidental): como os backups automáticos são mantidos após a exclusão, use o ARN do backup retido no lugar da instância de origem:

```bash
ARN=$(aws rds describe-db-instance-automated-backups --db-instance-identifier $DB \
  --query 'DBInstanceAutomatedBackups[0].DBInstanceAutomatedBackupsArn' --output text)
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-automated-backups-arn "$ARN" --target-db-instance-identifier $DB \
  --use-latest-restorable-time \
  --db-subnet-group-name simple-api-postgres-subnet-group --vpc-security-group-ids $SGRDS \
  --db-instance-class db.t4g.micro --no-multi-az --no-publicly-accessible
```

Para restaurar a partir de um snapshot específico, troque a chamada por `restore-db-instance-from-db-snapshot --db-snapshot-identifier rds:simple-api-postgres-<data>`.

**Se for preciso recuperar só alguns dados** (por exemplo uma tabela apagada), restaure ao lado com outro identificador (`${DB}-recovery`), extraia com `pg_dump` e carregue na instância principal. Assim a aplicação não sai do ar.

**Se o endpoint mudar** (passo 4 diferente do `DB_HOST` atual): registre uma nova revisão a partir da revisão **em execução** (não da que o Terraform criou, que usa a imagem `placeholder:latest`), troque só `DB_HOST` e atualize o serviço.

**Depois:** rode `terraform plan`. A instância restaurada traz diferenças (retenção, tags, parâmetros). Aplique para realinhar o state. O identificador é o mesmo, então o recurso continua o mesmo para o Terraform.

> **Ponto fraco conhecido (pendência P7 do README):** a aplicação não trata o evento `error` do pool. Uma conexão ociosa que cai pode derrubar o processo. O ECS recria a task e a conexão volta, mas por isso o `--force-new-deployment` do passo 4 evita conexões velhas.

### 5.3 Perda da AZ `us-east-1a` (NAT e task)

O NAT Gateway fica **só** na `us-east-1a`. Se essa AZ cair, tasks novas na `us-east-1b` não conseguem puxar a imagem do ECR nem ler o segredo. O serviço não volta sozinho. Recriar o NAT na `1b` e repontar a rota:

```bash
PUB1B=$(aws ec2 describe-subnets --filters Name=tag:Name,Values=public-1b --query 'Subnets[0].SubnetId' --output text)
EIP=$(aws ec2 allocate-address --domain vpc --query AllocationId --output text)
NAT=$(aws ec2 create-nat-gateway --subnet-id $PUB1B --allocation-id $EIP --query NatGateway.NatGatewayId --output text)
aws ec2 wait nat-gateway-available --nat-gateway-ids $NAT
# Para cada route table privada:
aws ec2 replace-route --route-table-id <rtb-privada> --destination-cidr-block 0.0.0.0/0 --nat-gateway-id $NAT
```

O Terraform vai acusar diferença nas rotas. Depois do incidente, ajuste o código (idealmente um NAT por AZ) e aplique.

### 5.4 Corrupção ou perda do state do Terraform

O state está no S3 com versionamento, então um `apply` ruim ou uma edição errada se desfazem restaurando a versão anterior:

```bash
BUCKET=simple-api-tfstate-<conta>
KEY=simple-api/terraform.tfstate
aws s3api list-object-versions --bucket $BUCKET --prefix $KEY --query 'Versions[*].[VersionId,LastModified,IsLatest]' --output text
aws s3api get-object --bucket $BUCKET --key $KEY --version-id <versão-boa> state-anterior.json
terraform state push state-anterior.json        # confira o serial antes: ele precisa ser maior que o atual, ou use -force
```

Um lock preso (por exemplo, `apply` interrompido) se libera com o ID que o Terraform mostra na mensagem de erro:

```bash
terraform force-unlock <LOCK_ID>
```

Para trabalhar em outra máquina: `terraform init "-backend-config=backend.hcl"`. O state contém a senha do banco em texto claro, então o bucket nunca pode ser aberto. A role da pipeline **não tem acesso** ao bucket nem à tabela de lock: só quem aplica o Terraform lê o state.
## 6. Recriar a infraestrutura com o mesmo código Terraform

Idempotência: `desired_count` e `task_definition` do serviço ECS estão em `ignore_changes`, então o Terraform não briga com o autoscaling nem com a pipeline. Todo o resto é declarativo.

Para **outra região ou conta**, o que precisa mudar e o que já é portável:

| Item | Situação | O que fazer |
|---|---|---|
| `region`, `availability_zones_public` e `availability_zones_private` | Fixos em `us-east-1` no `terraform.tfvars` | Trocar para a região nova (por exemplo `us-east-2a` e `us-east-2b`) |
| Nomes de IAM, segredo, ECR e RDS | Todos derivam de `project_name` | Na **mesma conta**, usar outro `project_name` (por exemplo `simple-api-dr`), porque IAM é global. Em conta nova, não precisa |
| OIDC Provider do GitHub | Criado à mão, uma vez por conta | Criar na conta nova antes do `apply` |
| `github_org_id`, `github_repo_id`, `github_branch` | Variáveis do módulo OIDC | Iguais, pois o repositório não muda |
| Bucket de state e `backend.hcl` | Um por conta e região | Criar o bucket e a tabela de lock, copiar `backend.hcl` (por exemplo `backend-dr.hcl`) com o bucket, a região e uma `key` própria, e iniciar com `terraform init "-backend-config=backend-dr.hcl"` |
| CIDRs | Independentes de região | Reutilizáveis |
| **Imagem no ECR** | O ECR novo nasce **vazio** e o serviço sobe com `placeholder:latest` | Rodar a pipeline para publicar a imagem. Com replicação de ECR (seção 7) a imagem já estaria lá |
| **Pipeline** | `AWS_REGION: us-east-1` e nomes de cluster e serviço fixos no arquivo | Editar o arquivo e atualizar o secret `AWS_ROLE_ARN` com o ARN da role nova (pendência P6) |
| **Banco** | O Terraform cria um RDS **vazio**. O módulo não aceita `snapshot_identifier` e a versão do PostgreSQL não está fixada | Restaurar o banco à parte e importá-lo com `terraform import module.data.module.rds.aws_db_instance.this <identificador>`, ou resolver P4 |
| URL da API | O endereço `execute-api` muda a cada API Gateway | Sem domínio próprio, os clientes precisam ser avisados (pendência P9) |

Sequência para uma região nova:

```bash
cd infrastructure
# ajustar region, AZs e project_name no tfvars; criar o bucket de state na região e o backend-dr.hcl
export TF_VAR_db_password='<senha>'
terraform init "-backend-config=backend-dr.hcl"
terraform plan && terraform apply   # cria os 5 stacks: network, data, iam, compute, edge
# ler o novo ARN da role, atualizar AWS_ROLE_ARN e a região na pipeline, e disparar um deploy
# restaurar o banco (seção 5.2 ou seção 7) e conferir /connect
```

Tempo estimado do `apply`: 15 a 25 minutos (o RDS é a parte mais lenta). Não foi medido nesta conta.

## 7. Proposto: sair de `us-east-1`

Hoje **nenhuma cópia de backup ou imagem sai da região**. Uma falha regional perde os dados. A proposta é de custo baixo, no estilo "backup e restauração":

1. **Replicar os backups automáticos do RDS** para `us-east-2`. A réplica leva também os logs de transação, então o PITR funciona na região de destino. Exige chave KMS na região de destino.
2. **Replicar o ECR** para `us-east-2`, para que a imagem já esteja lá.
3. **Manter o Terraform da região de DR pronto e sem aplicar** (custo zero) com o `project_name` e o state separados.
4. Durante o desastre: `terraform apply` na região de DR, restaurar o banco do backup replicado, repontar a pipeline e a URL.

Esboço (não aplicado; valide com `terraform plan`, em especial o que a replicação cruzada de uma instância criptografada exige):

```hcl
provider "aws" {
  alias  = "dr"
  region = "us-east-2"
}

resource "aws_kms_key" "rds_dr" {
  provider            = aws.dr
  description         = "Backups do RDS replicados para DR"
  enable_key_rotation = true
}

resource "aws_db_instance_automated_backups_replication" "dr" {
  provider               = aws.dr
  source_db_instance_arn = module.data.db_instance_arn   # exige expor o ARN (já existe no módulo rds) em stacks/data/outputs.tf
  kms_key_id             = aws_kms_key.rds_dr.arn
  retention_period       = 7
}

resource "aws_ecr_replication_configuration" "dr" {
  replication_configuration {
    rule {
      destination {
        region      = "us-east-2"
        registry_id = data.aws_caller_identity.current.account_id
      }
    }
  }
}
```

**Custo adicional estimado:** armazenamento dos backups replicados (dezenas de centavos para 20 GB) mais as imagens no ECR. **Meta:** RPO ≤ 15 min e RTO ≤ 4 h, a confirmar no exercício.

**Multi-AZ no RDS** (proposta separada, para o cenário de perda de AZ): dobra o custo da instância (cerca de US$ 12 a mais por mês), derruba o RTO para 1 a 2 minutos e leva o RPO a ~0. O módulo `rds` já aceita `multi_az`, mas o stack `data` não o repassa; é preciso expô-lo (pendência P4).

## 8. Riscos aceitos hoje

- Banco, task e NAT em uma só AZ cada um.
- Sem cópia fora da região.
- State com a senha do banco em texto claro (no S3 fechado, versionado e criptografado, mas ainda em texto claro dentro do arquivo).
- Alarmes sem assinante: nada notifica uma pessoa (P1 do README).
- Exclusão do segredo é imediata e definitiva (`recovery_window_in_days = 0`). A senha é recuperável porque o Terraform recria o segredo a partir de `TF_VAR_db_password`, **desde que você tenha guardado essa senha em um cofre**.
- O RDS pode ser excluído sem proteção e sem snapshot final (os backups automáticos retidos são a rede de segurança).
- Os RTOs são estimativas.

## 9. Exercício de DR (recomendado a cada 6 meses)

```
[ ] Restaurar o RDS por PITR em uma instância ao lado (${DB}-recovery) e conferir /connect contra ela
[ ] Medir o tempo real da restauração e comparar com a tabela da seção 2
[ ] Executar a seção 5.2 completa em um ambiente de teste e confirmar que o DB_HOST não muda
[ ] Simular a perda do NAT (seção 5.3) e medir o tempo até a API voltar
[ ] Fazer rollback para uma revisão anterior da task definition
[ ] Rodar terraform plan em uma região alternativa com project_name diferente e conferir que não há erro
[ ] Configurar o e-mail dos alarmes (P1), parar o serviço de propósito e confirmar que o `apigw-5xx-high` dispara e notifica
[ ] Restaurar uma versão anterior do state a partir do versionamento do S3 (seção 5.4)
[ ] Confirmar que a senha do banco está guardada fora do repositório e do state
```
