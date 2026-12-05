'use strict';

const fs = require('fs');

// ---------------------------------------------------------------------------
// TLS na conexão com o banco.
//
//   DB_SSL=false              desliga o TLS (use só no PostgreSQL local do
//                             docker-compose, que não tem certificado).
//   DB_SSL_CA_FILE=<caminho>  liga a VALIDAÇÃO do certificado do servidor usando
//                             o bundle de CAs indicado. O bundle do RDS já vem na
//                             imagem em /app/src/certs/rds-global-bundle.pem.
//
// Padrão (nenhuma das duas definida): TLS ligado, sem validar o certificado.
// É o comportamento histórico e exigido pelo RDS (rds.force_ssl = 1).
//
// DB_SSL=false tem precedência sobre DB_SSL_CA_FILE. Se DB_SSL_CA_FILE apontar
// para um arquivo inexistente, a leitura lança erro e a aplicação não sobe:
// falhar no boot é melhor do que cair em silêncio para "sem validação".
// ---------------------------------------------------------------------------
function buildSslConfig(env = process.env) {
  if (String(env.DB_SSL || 'true').toLowerCase() === 'false') {
    return false;
  }
  if (env.DB_SSL_CA_FILE) {
    return { ca: fs.readFileSync(env.DB_SSL_CA_FILE, 'utf8'), rejectUnauthorized: true };
  }
  return { rejectUnauthorized: false };
}

module.exports = { buildSslConfig };
