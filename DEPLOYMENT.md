# Deployment guide — Campus Wallet, full local stack (final project, B8)

Almazuly Dias (S23068801) · `RUN_ID=CWFB-S23068801-RUN01`

The whole system runs on one machine with Docker Compose: three YugabyteDB nodes (`yb1`, `yb2`, `yb3`,
replication factor 3), MinIO (S3-compatible object store), the FastAPI `api` and two backup workers.
Everything talks over the private Compose network; only the ports below are published on `localhost`.

| Port | Service | Use |
|---|---|---|
| 8000 | api | REST API, Swagger UI at `/docs` |
| 9000 / 9001 | minio | S3 API / MinIO web console |
| 5433 | yb1 | YSQL (PostgreSQL-compatible) |
| 15433 | yb1 | YugabyteDB UI |

## 1. Requirements

- Docker Desktop (tested: Docker 29.3.1, Compose v5.1.1). The final stack uses about 1.6 GB of RAM;
  the lab asks for 8 GB free — close heavy applications and watch `docker stats`.
- Git, and on Windows Git Bash (for `source`, `sha256sum`, `cmp`).
- AWS CLI v2 (only as an S3 client for the local MinIO) and Python 3 on the host (JSON parsing in demos).

## 2. Deploy from the release tag (clean checkout)

Always deploy the tagged release, not a working folder with experiments:

```bash
git clone https://github.com/d1kasso/campus-wallet-backup.git
cd campus-wallet-backup
git checkout final-release
cp .env.example .env
```

Edit `.env` and set real values (never commit this file):

| Variable | Value |
|---|---|
| `RUN_ID` | your unique run id, e.g. `CWFB-S23068801-RUN01` |
| `ADMIN_TOKEN` | long random secret (`python -c "import secrets; print(secrets.token_urlsafe(32))"`) |
| `DATABASE_URL` | `postgresql://yugabyte:yugabyte@yb1:5433,yb2:5433,yb3:5433/yugabyte?target_session_attrs=any` |
| `S3_BUCKET` | your bucket, e.g. `cwfb-s23068801-files` |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | dedicated MinIO root user and a strong password |
| `WORKER_DELAY_SECONDS` / `LEASE_SECONDS` | `0` / `15` (only change for the B5 experiment) |

## 3. Start the complete topology

```bash
set -a; source .env; set +a
docker compose --profile cluster up -d --build
```

The `cluster` profile adds `yb2`, `yb3` and `backup-worker-2` to `yb1`, `minio`, `api` and
`backup-worker-1`. The one-shot `yb-volume-init` container fixes the ownership of the database volumes
first and then exits with code 0 (this is expected).

First start only — create the private bucket with versioning:

```bash
aws s3api create-bucket --bucket "$S3_BUCKET" --endpoint-url http://localhost:9000
aws s3api put-bucket-versioning --bucket "$S3_BUCKET" --endpoint-url http://localhost:9000 \
  --versioning-configuration Status=Enabled
```

## 4. Verify

```bash
docker compose --profile cluster ps          # yb1 yb2 yb3 minio api backup-worker-1 backup-worker-2 running
curl http://localhost:8000/health             # {"status":"ok","run_id":"<RUN_ID>"}
docker compose exec yb1 bin/ysqlsh -h yb1 -U yugabyte -d yugabyte \
  -c 'SELECT host,port,node_type FROM yb_servers() ORDER BY host;'   # three rows
docker volume ls | grep campus-wallet-backup  # yb1-data yb2-data yb3-data minio-data
docker compose exec api pytest -q tests/test_integration.py          # 6 passed
```

Smoke tests (transfer → receipt backup, upload → loss → restore): see `README.md` and
`scripts/demo_endterm.sh`.

## 5. Redeploy and persistence

```bash
docker compose --profile cluster down        # removes containers, KEEPS named volumes
docker compose --profile cluster up -d
```

Accounts, transfers, ledger, the file catalogue and MinIO objects survive because they live in the
named volumes. `docker compose down -v` would delete the volumes — and with them all data.

A persistent volume is **not** a backup: it does not survive loss of the host or deletion of the volume.
The verified receipt/file backups in MinIO and the restore endpoint are the separate recovery mechanism.

## 6. Security

- `.env` is git-ignored; only `.env.example` with placeholders is committed.
- The bucket is private (anonymous requests → 403). Write routes need `X-Admin-Token`.
- The published ports are for local use only. On an untrusted network stop the stack when not in use:
  `docker compose --profile cluster stop`.
- The same Compose file works on a server later; only the host changes.
