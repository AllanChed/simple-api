'use strict';

// Teste de fumaça: sobe a API de verdade (processo filho) apontando para um
// banco que não existe e confere as rotas. Não precisa de PostgreSQL.

const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const net = require('node:net');
const path = require('node:path');

let child;
let base;
let logs = '';

function freePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address();
      srv.close(() => resolve(port));
    });
    srv.on('error', reject);
  });
}

async function waitUp(url, ms = 10_000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    try {
      const r = await fetch(url);
      if (r.ok) return;
    } catch {
      // ainda subindo
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error(`API não subiu em ${ms} ms. Logs:\n${logs}`);
}

before(async () => {
  const apiPort = await freePort();
  const deadDbPort = await freePort(); // porta livre, ou seja, ninguém escutando
  base = `http://127.0.0.1:${apiPort}`;
  child = spawn(process.execPath, [path.join(__dirname, '..', 'src', 'index.js')], {
    env: {
      ...process.env,
      API_PORT: String(apiPort),
      DB_HOST: '127.0.0.1',
      DB_PORT: String(deadDbPort),
      DB_USER: 'u',
      DB_PASSWORD: 'p',
      DB_DATABASE: 'd',
      DB_SSL: 'false',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  child.stdout.on('data', (d) => (logs += d));
  child.stderr.on('data', (d) => (logs += d));
  await waitUp(`${base}/health`);
});

after(() => {
  if (child && !child.killed) child.kill();
});

test('GET / responde 200 com mensagem e contador', async () => {
  const r = await fetch(`${base}/`);
  assert.equal(r.status, 200);
  const body = await r.json();
  assert.equal(body.message, 'API OK!');
  assert.equal(typeof body.request_id, 'number');
});

test('GET /health responde 200 sem depender do banco', async () => {
  const r = await fetch(`${base}/health`);
  assert.equal(r.status, 200);
  assert.equal((await r.json()).status, 'healthy');
});

test('GET /connect com banco inacessível responde 500 com a mensagem esperada, sem derrubar a API', async () => {
  const r = await fetch(`${base}/connect`);
  assert.equal(r.status, 500);
  assert.equal((await r.json()).message, 'Erro ao se conectar ao banco');
  // a API continua de pé depois da falha
  const h = await fetch(`${base}/health`);
  assert.equal(h.status, 200);
});

test('o contador de requisições incrementa a cada chamada', async () => {
  const a = (await (await fetch(`${base}/`)).json()).request_id;
  const b = (await (await fetch(`${base}/`)).json()).request_id;
  assert.equal(b, a + 1);
});

test('rota inexistente responde 404', async () => {
  const r = await fetch(`${base}/nao-existe`);
  assert.equal(r.status, 404);
});
