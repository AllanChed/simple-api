# =============================================================================
# Stage 1 — deps
# Instala apenas as dependências de produção.
# Separar este estágio do estágio final garante que o cache do npm ci seja
# reaproveitado em rebuilds onde apenas o código-fonte muda.
# =============================================================================
FROM node:22-alpine AS deps

WORKDIR /app

# Copia somente os manifestos de dependência primeiro.
# O layer de npm ci só é invalidado quando package*.json mudam.
COPY package.json package-lock.json ./

# --omit=dev garante que devDependencies não entrem na imagem final.
RUN npm ci --omit=dev

# =============================================================================
# Stage 2 — release
# Imagem final enxuta: copia somente node_modules de produção + código-fonte.
# =============================================================================
FROM node:22-alpine AS release

# Metadados da imagem (OCI Image Spec).
LABEL org.opencontainers.image.title="simple-api" \
      org.opencontainers.image.description="API Node.js + Express conectada a PostgreSQL" \
      org.opencontainers.image.source="https://github.com/kxctecnologia/simple-api"

WORKDIR /app

# ----------------------------------------------------------
# Usuário não-root (problema D2 do diagnóstico).
# node:22-alpine já inclui o usuário/grupo "node" (uid 1000).
# Criamos o diretório de trabalho com ownership correto antes
# de trocar de usuário, para evitar problemas de permissão.
# ----------------------------------------------------------
RUN chown node:node /app

USER node

# Copia node_modules do estágio anterior (já sem devDependencies).
COPY --chown=node:node --from=deps /app/node_modules ./node_modules

# Copia o código-fonte.
COPY --chown=node:node src/ ./src/
COPY --chown=node:node package.json ./

# Porta padrão da aplicação (pode ser sobrescrita por API_PORT em runtime).
EXPOSE 3000

# ----------------------------------------------------------
# Health check no nível de container (problema D5 do diagnóstico).
# O ECS Task Definition também configura health check, mas ter
# a instrução no Dockerfile garante verificação mesmo em ambientes
# sem orquestrador (docker run, docker-compose).
# ----------------------------------------------------------
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://localhost:3000/health || exit 1

# ----------------------------------------------------------
# ENTRYPOINT com node diretamente como PID 1 (problema D3 do diagnóstico).
# "npm run start" como CMD coloca npm como PID 1; npm não repassa SIGTERM
# ao Node.js, tornando o graceful shutdown ineficaz.
# Com node como ENTRYPOINT e CMD como argumento, o processo Node recebe
# o sinal diretamente.
# ----------------------------------------------------------
ENTRYPOINT ["node"]
CMD ["src/index.js"]
