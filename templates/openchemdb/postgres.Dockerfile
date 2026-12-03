# Keep PG major 16, but use Trixie's newer RDKit cartridge. Bookworm's
# 202303.3 package has operator definitions rejected by PostgreSQL 16.16.
FROM postgres:16-trixie
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-16-rdkit \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' postgresql-16-rdkit)" ge 202409.2 \
    && rm -rf /var/lib/apt/lists/*
