# syntax=docker/dockerfile:1

# --- production dependencies only --------------------------------------------
# Runs on the build host's architecture: the dependencies are pure JavaScript.
FROM --platform=$BUILDPLATFORM node:26-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

# --- runtime -----------------------------------------------------------------
# No build stage: Node 26 runs the TypeScript sources directly (type stripping).
FROM node:26-alpine AS runtime
WORKDIR /app
ENV NODE_ENV=production \
    PORT=8080
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src

EXPOSE 8080
# Non-root user provided by the official Node images.
USER node
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=10 \
    CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
# node is PID 1 and handles SIGTERM itself (graceful shutdown in src/main.ts).
CMD ["node", "src/main.ts"]
