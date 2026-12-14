FROM node:24-bookworm-slim

WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

COPY src/ ./src/
COPY schema/ ./schema/
COPY migrations/ ./migrations/
COPY scripts/migrate.js scripts/bootstrap-db.js ./scripts/

USER node
CMD ["node", "src/server.js"]
