# Stage 1: Build the React app
FROM node:22-alpine AS client-build
WORKDIR /app/client
COPY client/package*.json ./
RUN npm ci
COPY client/ ./
RUN npm run build

# Stage 2: Production server
# Use Debian slim (glibc) — required for duckdb native bindings
FROM node:22-slim
WORKDIR /app
COPY server/package*.json ./
RUN npm ci --omit=dev
COPY server/index.js ./
COPY --from=client-build /app/client/dist ./public
# DuckDB file lives next to the server; baked in at image build time
COPY data.duckdb ./data.duckdb
EXPOSE 3000
ENV PORT=3000
CMD ["node", "index.js"]
