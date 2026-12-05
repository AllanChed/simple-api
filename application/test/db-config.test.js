'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const tls = require('node:tls');

const { buildSslConfig } = require('../src/db-config');

const BUNDLE = path.join(__dirname, '..', 'src', 'certs', 'rds-global-bundle.pem');

test('padrão: TLS ligado, sem validar o certificado (comportamento histórico)', () => {
  assert.deepEqual(buildSslConfig({}), { rejectUnauthorized: false });
});

test('DB_SSL=true explícito equivale ao padrão', () => {
  assert.deepEqual(buildSslConfig({ DB_SSL: 'true' }), { rejectUnauthorized: false });
});

test('DB_SSL=false desliga o TLS (qualquer capitalização)', () => {
  for (const v of ['false', 'FALSE', 'False']) {
    assert.equal(buildSslConfig({ DB_SSL: v }), false, `DB_SSL=${v}`);
  }
});

test('valores diferentes de "false" não desligam o TLS', () => {
  for (const v of ['0', 'no', 'off', '', 'banana']) {
    assert.notEqual(buildSslConfig({ DB_SSL: v }), false, `DB_SSL=${JSON.stringify(v)}`);
  }
});

test('DB_SSL_CA_FILE liga a validação do certificado com o conteúdo do arquivo', () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'dbssl-'));
  const file = path.join(tmp, 'ca.pem');
  fs.writeFileSync(file, 'conteudo-do-ca');
  try {
    const cfg = buildSslConfig({ DB_SSL_CA_FILE: file });
    assert.equal(cfg.rejectUnauthorized, true);
    assert.equal(cfg.ca, 'conteudo-do-ca');
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test('DB_SSL=false tem precedência sobre DB_SSL_CA_FILE (o arquivo nem é lido)', () => {
  assert.equal(buildSslConfig({ DB_SSL: 'false', DB_SSL_CA_FILE: '/nao/existe.pem' }), false);
});

test('DB_SSL_CA_FILE inexistente falha alto, sem cair em "sem validação"', () => {
  assert.throws(() => buildSslConfig({ DB_SSL_CA_FILE: '/nao/existe.pem' }), { code: 'ENOENT' });
});

test('o bundle de CAs do RDS versionado no repositório é válido', () => {
  const pem = fs.readFileSync(BUNDLE, 'utf8');
  const certs = pem.match(/-----BEGIN CERTIFICATE-----/g) || [];
  assert.ok(certs.length > 100, `esperava mais de 100 certificados, achei ${certs.length}`);
  assert.ok(!pem.includes('PRIVATE KEY'), 'o bundle não pode conter chave privada');
  // O Node precisa conseguir carregar o bundle inteiro como lista de CAs.
  assert.doesNotThrow(() => tls.createSecureContext({ ca: pem }));
});

test('buildSslConfig com o bundle real devolve uma configuração utilizável pelo pg', () => {
  const cfg = buildSslConfig({ DB_SSL_CA_FILE: BUNDLE });
  assert.equal(cfg.rejectUnauthorized, true);
  assert.doesNotThrow(() => tls.createSecureContext({ ca: cfg.ca }));
});
