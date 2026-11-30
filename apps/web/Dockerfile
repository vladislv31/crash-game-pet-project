# syntax=docker/dockerfile:1
# Build from the repository root (ADR-0010):
#   docker build -f apps/web/Dockerfile -t crash/web .
ARG NODE_VERSION=24

FROM node:${NODE_VERSION}-slim AS deps
WORKDIR /app
# npm ci checks the whole lockfile, so every workspace manifest is needed, not only this app's.
COPY package.json package-lock.json ./
COPY packages/contracts/package.json packages/contracts/
COPY apps/game-server/package.json apps/game-server/
COPY apps/load-generator/package.json apps/load-generator/
COPY apps/web/package.json apps/web/

FROM deps AS build
RUN --mount=type=cache,target=/root/.npm npm ci --workspace web --include-workspace-root
COPY tsconfig.base.json ./
COPY packages/contracts packages/contracts
COPY apps/web apps/web
RUN npm run build --workspace web

# Static files only at runtime: no Node, no node_modules.
FROM nginxinc/nginx-unprivileged:1.30-alpine AS runtime
# Compose service names; other environments override them.
ENV GAME_SERVER_ADDR=game-server:3000 \
    LOAD_GENERATOR_ADDR=load-generator:3100
COPY apps/web/nginx/default.conf.template /etc/nginx/templates/
COPY --from=build /app/apps/web/dist /usr/share/nginx/html
EXPOSE 8080
# SIGQUIT (the base image's stop signal) waits for open WebSockets forever, so Docker would SIGKILL nginx after
# 10 s; this caps the wait, and clients reconnect. The directive belongs to the main context, out of conf.d's reach.
CMD ["nginx", "-g", "daemon off; worker_shutdown_timeout 5s;"]
