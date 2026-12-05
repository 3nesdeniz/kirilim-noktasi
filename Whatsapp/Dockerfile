# Sunucu imajı: deploy/docker-compose.yml kurar. Oturum (auth/) imaja girmez, birimle bağlanır.
FROM node:22-slim
WORKDIR /app
ENV NODE_ENV=production \
    KALKAN_WA_AUTH=/auth
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts --omit=dev
COPY src ./src
COPY assets ./assets
CMD ["node", "src/index.js"]
