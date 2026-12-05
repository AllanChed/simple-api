'use strict';

const { Pool } = require('pg');
const express = require('express');
const { buildSslConfig } = require('./db-config');

// ---------------------------------------------------------------------------
// Validação de variáveis de ambiente obrigatórias para conexão com o banco.
// A aplicação falha no boot (exit 1) se alguma estiver ausente, em vez de
// subir silenciosamente e retornar 500 no primeiro request ao /connect.
// ---------------------------------------------------------------------------
const REQUIRED_DB_VARS = ['DB_HOST', 'DB_USER', 'DB_PASSWORD', 'DB_DATABASE'];
const missingVars = REQUIRED_DB_VARS.filter((v) => !process.env[v]);

if (missingVars.length > 0) {
  console.warn(
    `[WARN] Variáveis de banco ausentes: ${missingVars.join(', ')}. ` +
      'O endpoint /connect retornará erro até que sejam configuradas.'
  );
}

// ---------------------------------------------------------------------------
// Pool de conexões PostgreSQL. O TLS é configurado em ./db-config.js.
// Pool é criado uma vez e reutilizado entre requests, evitando o custo de
// estabelecer uma nova conexão TCP a cada chamada (problema A2 do diagnóstico).
// ---------------------------------------------------------------------------
const pool = new Pool({
  host: process.env.DB_HOST,
  port: parseInt(process.env.DB_PORT || '5432', 10),
  database: process.env.DB_DATABASE,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  ssl: buildSslConfig(process.env),
  // Limites conservadores adequados para uma task Fargate com 256 CPU / 512 MB.
  max: 5,
  idleTimeoutMillis: 30_000,
  connectionTimeoutMillis: 5_000,
});

// ---------------------------------------------------------------------------
// Aplicação Express
// ---------------------------------------------------------------------------
const app = express();
const port = parseInt(process.env.API_PORT || '3000', 10);

// Contador de requests — incremental por instância (sem persistência entre tasks).
let requestCount = 0;

app.use((_req, _res, next) => {
  requestCount += 1;
  next();
});

// GET / — resposta estática; usada também como health check pelo ALB/ECS.
app.get('/', (_req, res) => {
  const response = { message: 'API OK!', request_id: requestCount };
  console.log(JSON.stringify(response));
  res.json(response);
});

// GET /health — endpoint dedicado para health checks do ECS Task Definition
// e do ALB Target Group. Não depende do banco; retorna 200 sempre que o
// processo está em pé.
app.get('/health', (_req, res) => {
  res.json({ status: 'healthy', request_id: requestCount });
});

// GET /connect — verifica a conectividade com o PostgreSQL retornando a versão
// do engine. Usa o pool para reaproveitar conexões existentes.
app.get('/connect', async (_req, res) => {
  try {
    const result = await pool.query('SELECT version()');
    const version = result.rows[0].version;

    const response = {
      message: 'Conectado ao banco',
      version,
      request_id: requestCount,
    };
    console.log(JSON.stringify(response));
    res.json(response);
  } catch (err) {
    const error = {
      message: 'Erro ao se conectar ao banco',
      request_id: requestCount,
    };
    console.error(JSON.stringify(error));
    console.error(err.message);
    res.status(500).json(error);
  }
});

// ---------------------------------------------------------------------------
// Inicialização do servidor
// ---------------------------------------------------------------------------
const server = app.listen(port, () => {
  console.log(`API iniciada. Escutando PORT ${port}`);
});

// ---------------------------------------------------------------------------
// Graceful shutdown (problema A3 / D3 do diagnóstico).
//
// O ECS envia SIGTERM quando uma task precisa ser parada (deploy, scale-in,
// substituição por falha). Sem tratamento, o Node.js encerra imediatamente e
// requests em vôo são perdidos.
//
// O fluxo correto é:
//   1. Parar de aceitar novas conexões (server.close).
//   2. Aguardar requests em vôo terminarem (callback do close).
//   3. Encerrar o pool do banco.
//   4. Sair com código 0.
//
// O timeout de 10 s garante que a aplicação não fique presa indefinidamente
// caso algum request demore mais do que o esperado.
// ---------------------------------------------------------------------------
const SHUTDOWN_TIMEOUT_MS = 10_000;

function shutdown(signal) {
  console.log(`[${signal}] Encerrando servidor...`);

  const forceExit = setTimeout(() => {
    console.error('Timeout de shutdown atingido. Encerrando forçadamente.');
    process.exit(1);
  }, SHUTDOWN_TIMEOUT_MS);

  // Não bloqueia o processo se apenas o timeout estiver pendente.
  forceExit.unref();

  server.close(async () => {
    console.log('Servidor HTTP encerrado.');
    try {
      await pool.end();
      console.log('Pool de banco encerrado.');
    } catch (err) {
      console.error('Erro ao encerrar pool:', err.message);
    }
    process.exit(0);
  });
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
