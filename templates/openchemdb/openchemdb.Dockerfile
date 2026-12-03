FROM alpine:3.22 AS source
ARG OPENCHEMDB_SOURCE_REVISION=d5176a6b731113df93799fe0804db2427c3e166b
# Download source only, not Git history or the optional reaction database.
ADD https://codeload.github.com/sslavasha01-oss/OpenChemDb/tar.gz/${OPENCHEMDB_SOURCE_REVISION} /tmp/source.tar.gz
RUN mkdir /source && tar -xzf /tmp/source.tar.gz -C /source --strip-components=1

# Mirror the reviewed upstream backend Dockerfile using the downloaded source.
FROM python:3.12-slim AS backend
RUN apt-get update && apt-get install -y --no-install-recommends \
    libxrender1 libxext6 libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*
RUN groupadd -g 1000 chemist && useradd -u 1000 -g chemist -m -s /bin/bash chemist
WORKDIR /app
COPY --from=source /source/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY --from=source --chown=chemist:chemist /source/alembic.ini ./
COPY --from=source --chown=chemist:chemist /source/migrations ./migrations
COPY --from=source --chown=chemist:chemist /source/app ./app
RUN mkdir /app/data && chown chemist:chemist /app/data
USER chemist
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

FROM node:22-alpine AS frontend-build
WORKDIR /app
COPY --from=source /source/frontend/package*.json ./
RUN npm ci
COPY --from=source /source/frontend/ ./
RUN npm run build

FROM caddy:2-alpine AS frontend
COPY --from=frontend-build /app/dist /usr/share/caddy
