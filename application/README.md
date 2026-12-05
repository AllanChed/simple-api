# simple-api

## Descrição
Uma API em Node.js utilizando o Express Framework que realiza a conexão com um banco de dados PostgreSQL.

## Como utilizar
O comando para iniciar a API é **npm run start**

## Rotas
| Rota | Método | Descrição |
| --- | --- | --- |
/ | GET | Retorna uma mensagem estática.
/health | GET | Health check. Não depende do banco. Usado pelo ECS e pelo registro no Cloud Map.
/connect | GET | Realiza a conexão com o banco e retorna a versão da engine.

## Variáveis de Ambiente
| Nome | Description  | Padrão |
| --- |  --- |  --- |
API_PORT | Port da API Node | 3000
DB_DATABASE | Database do banco de dados | 
DB_HOST | Endereço do banco de dados | 
DB_PORT | Port do banco de dados | 5432
DB_USER | Usuário do banco de dados | 
DB_PASSWORD | Senha do banco de dados | 
DB_SSL | `false` desliga o TLS na conexão com o banco (só para PostgreSQL local sem certificado) | `true`
DB_SSL_CA_FILE | Caminho de um bundle de CAs. Quando definido, liga a **validação** do certificado do servidor | (vazio)

## Conexão com o banco
A API usa um `pg.Pool` (máx. 5 conexões) e abre a conexão **com TLS por padrão**, porque o RDS PostgreSQL exige (`rds.force_ssl = 1`).
A configuração está em `src/db-config.js`:

| Variáveis | Comportamento |
| --- | --- |
| nenhuma (padrão, usado em produção hoje) | TLS ligado, **sem validar** o certificado do servidor |
| `DB_SSL=false` | TLS desligado. É o que o `docker-compose.yml` define, porque o PostgreSQL local não tem certificado |
| `DB_SSL_CA_FILE=/app/src/certs/rds-global-bundle.pem` | TLS ligado **com validação** do certificado. O bundle de CAs do RDS vai dentro da imagem |

`DB_SSL=false` tem precedência. Se `DB_SSL_CA_FILE` apontar para um arquivo que não existe, a API **não sobe** (falha no boot), em vez de cair em silêncio para "sem validação".

## Testes
```bash
npm ci
npm test        # node --test: 14 testes, sem dependências além do próprio Node
```

- `test/db-config.test.js`: a configuração de TLS (padrão, `DB_SSL`, `DB_SSL_CA_FILE`, precedência, erro de arquivo inexistente) e a validade do bundle de CAs versionado.
- `test/api.smoke.test.js`: sobe a API de verdade apontando para um banco inexistente e confere `/`, `/health`, `/connect` (500 sem derrubar a API), o contador e o 404.
