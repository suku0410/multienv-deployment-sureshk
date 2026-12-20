# ---------- Stage 1: build the React app ----------
FROM node:20-alpine AS build
WORKDIR /app

COPY package*.json ./
RUN npm install --no-audit --no-fund

COPY . .

# API paths baked into the bundle at build time (see frontend/.env)
ARG REACT_APP_DEV_API_URL=/api/dev
ARG REACT_APP_PROD_API_URL=/api/prod
ENV REACT_APP_DEV_API_URL=$REACT_APP_DEV_API_URL \
    REACT_APP_PROD_API_URL=$REACT_APP_PROD_API_URL \
    GENERATE_SOURCEMAP=false \
    DISABLE_ESLINT_PLUGIN=true
RUN npm run build

# ---------- Stage 2: serve on port 3000 with nginx ----------
FROM nginx:1.27-alpine

ENV DEV_BACKEND_URL=http://backend-dev:3001 \
    PROD_BACKEND_URL=http://backend-prod:3002 \
    NGINX_ENVSUBST_FILTER="^(DEV_BACKEND_URL|PROD_BACKEND_URL)$"

RUN rm /etc/nginx/conf.d/default.conf
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /app/build /usr/share/nginx/html

EXPOSE 3000
HEALTHCHECK --interval=15s --timeout=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/healthz || exit 1
CMD ["nginx", "-g", "daemon off;"]
