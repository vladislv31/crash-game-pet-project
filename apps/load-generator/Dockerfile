# syntax=docker/dockerfile:1
# Build from the repository root (ADR-0010):
#   docker build -f apps/load-generator/Dockerfile --build-arg COMMIT_HASH=$(git rev-parse --short HEAD) -t crash/load-generator .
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
RUN --mount=type=cache,target=/root/.npm npm ci --workspace load-generator --include-workspace-root
COPY tsconfig.base.json ./
COPY packages/contracts packages/contracts
COPY apps/load-generator apps/load-generator
RUN npm run build --workspace load-generator

FROM deps AS runtime
ENV NODE_ENV=production
RUN --mount=type=cache,target=/root/.npm npm ci --omit=dev --workspace load-generator
# packages/contracts is not copied: it is types only and every import of it is `import type`, erased by tsc.
COPY --from=build /app/apps/load-generator/dist apps/load-generator/dist
# Late, so a new commit does not invalidate the dependency layer above.
ARG COMMIT_HASH=unknown
ENV COMMIT_HASH=${COMMIT_HASH}
USER node
WORKDIR /app/apps/load-generator
EXPOSE 3100
# node itself is PID 1, so SIGTERM reaches the handler in main.ts; npm would not forward it.
CMD ["node", "dist/main"]
