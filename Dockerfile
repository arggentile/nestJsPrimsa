# ============================================
# ETAPA 1: Builder
# Instala TODO (incluidas devDependencies) y compila TypeScript a JavaScript
# ============================================
FROM node:20-alpine AS builder

WORKDIR /app

RUN apk add --no-cache openssl python3 make g++

ENV NODE_OPTIONS="--max-old-space-size=2048"

# npm ci es más rápido y determinístico que npm install
# Requiere package-lock.json (que ya deberías tener)
COPY package*.json ./
RUN npm ci --no-audit --no-fund

# Copiamos el schema y generamos el cliente Prisma
COPY prisma ./prisma
#RUN npx prisma generate

# Copiamos código fuente y compilamos TypeScript → JavaScript
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

# ============================================
# ETAPA 2: Runtime
# Solo lo necesario para ejecutar. Sin devDependencies, sin TypeScript.
# ============================================
FROM node:20-alpine AS production

WORKDIR /app

# Solo openssl acá, no necesitamos build tools en runtime
RUN apk add --no-cache openssl

# Instalar SOLO dependencias de producción (skip devDependencies)
COPY package*.json ./
RUN npm ci --omit=dev --no-audit --no-fund && \
    npm cache clean --force

# Copiar el código compilado y el cliente Prisma desde la etapa builder
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/node_modules/.prisma ./node_modules/.prisma
COPY --from=builder /app/node_modules/@prisma ./node_modules/@prisma
COPY prisma ./prisma

# Crear usuario no-root por seguridad
# Correr como root en contenedores es una mala práctica
RUN addgroup -g 1001 -S nodejs && \
    adduser -S nodejs -u 1001 -G nodejs

# Cambiar ownership de los archivos al usuario nodejs
RUN chown -R nodejs:nodejs /app

# Cambiar al usuario no-root
USER nodejs

EXPOSE 3001

# Ejecutamos JavaScript compilado directamente con node (no tsx)
CMD ["node", "dist/index.js"]