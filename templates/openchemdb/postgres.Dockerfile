# Pin the Debian suite so postgresql-16-rdkit remains available for PG 16.
FROM postgres:16-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-16-rdkit \
    && rm -rf /var/lib/apt/lists/*
