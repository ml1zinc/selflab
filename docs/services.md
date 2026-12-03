# Immich, Navidrome, and OpenChemDB

Prepared 2026-12-02. These stacks have not been built, deployed, or tested here;
Compose and `setup.py` validation is left to the operator as requested.
Run commands from the repository root. No existing `.env` or runtime data was changed.

## Common preparation and access

- Manually merge the relevant new `.env.sample` sections into `.env`. Set non-empty
  secrets, choose a reviewed `NAVIDROME_VERSION`, and configure `INTERNAL_NETWORK`.
  Do not regenerate the sample from your real secrets. Setup reads literal values:
  use unquoted values and no `${OTHER_VARIABLE}` references.
- Use the privileged Python 3.12+ interpreter/virtualenv with `requirements.txt`
  installed to run setup. The examples use `python3`; select the appropriate
  interpreter for your installation. Setup performs `chown`.
- Published web ports default to `127.0.0.1`. For remote access, bind to the host's
  private/VPN address and restrict it with a firewall. `0.0.0.0` exposes every
  interface; it is not needed just to use a VPN.
- The app-facing default network uses `${INTERNAL_NETWORK}` as in the other
  repository stacks. DB/cache services use project-private internal networks and
  publish no host ports. These stacks do not need shared PostgreSQL/Valkey or
  `--setup_db`.
- Optional routes: `python3 setup.py --setup_caddy immich` (or `navidrome`,
  `openchemdb`). These generate `<service>.${DESEC_DOMAIN}` routes to
  `WG_INTERNAL_SERVER:<SERVICE>_PORT`, following existing repository behavior.
  Bind the app's port to that reachable VPN address first: a Caddy container or
  remote Caddy cannot reach the host's `127.0.0.1` through its own loopback.
  Route generation overwrites existing route content. It does not reload Caddy.
- Setup copies templates only when the destination does not exist. To apply later
  edits, explicitly update the corresponding generated config/build file after
  reviewing differences; do not delete application data to refresh templates.

## Immich

```bash
python3 setup.py --setup immich
bash deploy.sh immich
```

- CPU-only server and machine learning; no GPU mappings or external library mounts
  are assumed. The first registered account becomes administrator: create it before
  allowing other users access.
- The configuration follows the **v3.4.2 release Compose asset**, including its
  pinned vector-enabled PostgreSQL and Valkey images. Both Immich app images use
  `IMMICH_VERSION`. Compare the release's Compose and upgrade notes before changing
  versions; do not independently switch DB major versions or substitute vanilla PG.
- `data/immich/library` is the entire `/data` upload/media tree;
  `data/immich/postgres` is PostgreSQL's persistent state;
  `data/immich/model-cache` is replaceable downloaded ML models. The database
  entrypoint establishes its own ownership; do not chown it to UID 1000.
- Keep PGDATA on a local filesystem, not SMB/NFS. Set `IMMICH_DB_STORAGE_TYPE=HDD`
  for rotating disks. Plan disk space for originals, thumbnails, transcoded video,
  database, and backups. ML needs network access to download models.
- Back up both the database (a consistent dump) and the media tree. Immich's DB
  backups alone are not a photo backup. Originals should have an independent copy.

Sources: [installation](https://docs.immich.app/install/docker-compose),
[release Compose](https://github.com/immich-app/immich/releases/download/v3.4.2/docker-compose.yml).

## Navidrome

Set `NAVIDROME_MUSIC_PATH` to an **existing absolute host directory**, then:

```bash
python3 setup.py --setup navidrome
bash deploy.sh navidrome
```

- `NAVIDROME_UID:GID` must own `data/navidrome/data` and have read/traverse access
  to the music directory and its parents. Setup only changes the data-directory
  owner; it never creates or chowns your music library.
- Music is mounted read-only at `/music`; SQLite, settings, artwork, and cache are
  in `data/navidrome/data`. No extra template or external database is needed.
- Create the first administrator through the UI before exposing access.
- Back up music separately from app state. Stop Navidrome for a consistent copy of
  the data directory, or use the chosen release's documented SQLite backup method.

Source: [official Docker installation](https://www.navidrome.org/docs/installation/docker/).

## OpenChemDB

### Source and empty first start

Chosen mode: local attachments, no external email/R2 integration, password login
enabled, expiring authorization. Keep this service private/VPN-only: local mode
allows self-registration without email verification, and upstream is not security
hardened by this integration. Disabling the frontend login is not an access-control
boundary. The upstream source has no license declaration at the reviewed revision;
review permissions before redistribution.

Use long random **alphanumeric** database passwords: URLs are assembled without
percent-encoding. Set `OPENCHEMDB_URL` to the actual browser-facing origin (including
HTTPS if proxied), and generate a strong `OPENCHEMDB_SECRET_KEY`.

Setup prepares directories and build files; it does not download sources or run
database migrations. During Docker builds, both images download the GitHub source
tarball pinned by `OPENCHEMDB_SOURCE_REVISION` (default:
`d5176a6b731113df93799fe0804db2427c3e166b`). No Git installation, manual clone,
or host `source/` directory is required. The optional **reaction database archive**
is never downloaded automatically.

```bash
python3 setup.py --setup openchemdb
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml build
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml up -d openchemdb-users-db openchemdb-archive-db openchemdb-valkey
```

Wait for **both databases to be healthy and initialization to finish**, then:

```bash
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml run --rm --no-deps openchemdb-app alembic upgrade head
bash deploy.sh openchemdb
```

Migrations are explicit rather than automatic on every restart. If a migration
fails, stop here and inspect it; do not stamp `head` just to bypass errors. This
integration does not patch upstream application or migration code.

The frontend is built into a Caddy image rather than a one-shot dist-copy
container. Its local HTTP Caddy strips `/api/` before forwarding to FastAPI; all
browser API traffic is same-origin. External TLS belongs to the existing edge
Caddy. No Docker socket, cloud tunnel, billing scheduler, or broad root `.env`
mount is included. Redis-compatible Valkey supplies the backend cache/limiter.
The RDKit image keeps PostgreSQL major 16 on Debian Trixie for its newer RDKit
package and rejects package versions older than 202409.2 at build time.
Bookworm's RDKit 202303.3 / cartridge 4.3.0 has operator definitions rejected by
PostgreSQL 16.16. Database builds use a small dedicated build directory, not
persistent data. Do not change the Debian suite against an existing populated
cluster without a backup/restore and collation/index compatibility plan.
The multi-stage `templates/openchemdb/openchemdb.Dockerfile` builds backend and
frontend targets from the same source revision. Its backend instructions mirror
the reviewed upstream Dockerfile; review them along with dependencies/migrations
when updating the revision. Builds need internet access for the source archive,
base images, and package dependencies; unchanged source layers can be cached.

If you already ran setup with the previous local-checkout version, run
`python3 setup.py --setup openchemdb` to create the newly named
`data/openchemdb/build/openchemdb.Dockerfile` before building. Existing
`source/` and `build/frontend.Dockerfile` files are no longer used and are left
untouched. Subsequent edits to the new template still require explicitly updating
its generated copy because setup skips existing destinations.

### Recovery from the old RDKit installation failure (fresh installation only)

Symptom: the first migration fails at `CREATE EXTENSION rdkit` with
`commutator operator = is already the commutator of operator =`, followed by
application errors that `users` does not exist. The initial migration did not
create the application tables; deployment cannot replace successful migrations.
See [PostgreSQL 16.16 operator checks](https://www.postgresql.org/docs/release/16.16/)
and [RDKit's operator fix](https://github.com/rdkit/rdkit/pull/7596).

The following clean reset is only for an installation with **no valuable stored
data**, as confirmed by the operator. It preserves the old clusters and import
files under a unique recovery directory, and starts **empty databases first**.
The archive import is deliberately deferred to avoid mixing imported schema or
old extension versions with first-time migrations. It requires enough free disk
space for the new clusters alongside the old ones. Do not delete the saved files
until recovery is confirmed; the old clusters are not a logical portable backup.

After updating this repository's template, run from the repository root:

```bash
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml down
sudo cp templates/openchemdb/postgres.Dockerfile data/openchemdb/build/postgres.Dockerfile
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml build --pull --no-cache openchemdb-users-db openchemdb-archive-db
```

Proceed only if the build succeeds. Stop all OpenChemDB containers before moving
the clusters. Preserve all three directories (including the uncertain import):

```bash
recovery_dir="$(mktemp -d ./data/openchemdb/pre-rdkit-fix.XXXXXX)"
sudo mv -- data/openchemdb/users data/openchemdb/archive data/openchemdb/init_archive_db "$recovery_dir/"
sudo install -d -m 700 -o 0 -g 0 data/openchemdb/users data/openchemdb/archive
sudo install -d -m 755 -o 1000 -g 1000 data/openchemdb/init_archive_db
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml up -d openchemdb-users-db openchemdb-archive-db openchemdb-valkey
```

Wait for both databases to be healthy, then run the migrations:

```bash
docker-compose -p homelab_openchemdb -f docker-compose.openchemdb.yml run --rm --no-deps openchemdb-app alembic upgrade head
```

Only if migrations finish successfully, deploy the app with `bash deploy.sh
openchemdb`. On any error, stop and inspect it rather than stamping `head` or
continuing deployment. This procedure does not import public reaction records.
Keep `$recovery_dir/init_archive_db` aside until its dump format, schema,
extension versions, and migration revision have been inspected for a deliberate
restore; do not simply copy it back into an already initialized cluster.

These recovery commands are operator instructions, not commands executed or
validated by the agent. `.env` and runtime data were not modified by the agent.

### Persistent paths and optional public archive

| Host path | Purpose |
| --- | --- |
| `data/openchemdb/build` | Generated Dockerfiles |
| `data/openchemdb/conf/Caddyfile` | Generated frontend/proxy config |
| `data/openchemdb/users` | Users PostgreSQL PGDATA (managed by PG entrypoint) |
| `data/openchemdb/archive` | Archive PostgreSQL PGDATA (managed by PG entrypoint) |
| `data/openchemdb/init_archive_db` | Optional first-initialization SQL/scripts |
| `data/openchemdb/app/user_files` | Local user attachments/import/export files |
| `data/openchemdb/app/SOP` | Optional book/document files |

The empty setup needs no downloaded archive. To use the public dump later:

1. Download [upstream data.7z](https://data.openchemdb.com/database-dump/data.7z)
   yourself and extract to a separate staging location; inspect its layout first.
   **Do not extract directly over this repository's `data/`**, which contains
   unrelated live services. Upstream says archive initialization can take 5 hours.
2. Before the archive database's **first start**, place the extracted contents of
   upstream `data/init_archive_db/` into `data/openchemdb/init_archive_db/`, and
   any SOP files into `data/openchemdb/app/SOP/`. Plain `.sql`, `.sql.gz`, and
   supported executable scripts are processed by the PG entrypoint only when
   `data/openchemdb/archive` is empty. Custom-format dumps require `pg_restore`;
   simply placing a `.dump` file there does not restore it.
3. Initialize just the databases as above, wait for the import to finish, then
   inspect the dump's schema and Alembic revision before applying migrations.
   A dump can already contain schema/migration state; do not blindly rerun schema
   creation or stamp a revision. Check any hardcoded database/role names in scripts
   against your environment settings.
4. If already running the empty installation, initialization scripts will **not**
   run again. Back up the existing databases, stop the app, and plan a deliberate
   restore into a separate fresh archive database. Do not delete PGDATA or replace
   it with unverified archive contents. If supplied as a physical cluster, require
   matching PG major version/extensions/ownership and use a separate restore plan.

Back up both databases plus `app/` coherently. Never reuse the upstream suggestion
to chown the entire `data/` tree: it contains other stacks, and PostgreSQL data
must not be owned by the app's UID 1000. App files use upstream UID/GID 1000.
For updates, back up first, review and set `OPENCHEMDB_SOURCE_REVISION` to a new
full upstream commit SHA in `.env`, review the build template, rebuild,
stop the app while running migrations, then deploy. Root environment changes are
read directly by Compose; template edits need explicit copying as described above.

Source: [upstream repository and README](https://github.com/sslavasha01-oss/OpenChemDb/tree/d5176a6b731113df93799fe0804db2427c3e166b).
