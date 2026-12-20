# Campus Wallet, Receipt Backup and Recovery

CSS4004 Distributed and Cloud Computing — Almazuly Dias (S23068801), `RUN_ID=CWFB-S23068801-RUN01`.

This repository combines two assessments in one system:

- **Endterm pre-defense (40 points, tag `endterm`):** file upload, catalogue metadata, SHA-256
  verification, background backup, simulated loss of an original, and byte-identical restore.
- **Final project (100 points):** atomic wallet transfers, double-entry ledger, deterministic JSON
  receipts, three YugabyteDB nodes, two backup workers, lease recovery, Raft failure experiments,
  full local Docker Compose deployment.

Based on the course reference implementation ("Campus Wallet, Receipt Backup and Recovery — Full Lab
Tutorial", Part C). Changes of my own are listed in [Changes vs. reference](#changes-vs-reference).

## Endterm architecture

```
client (curl / pytest)
   │  POST /files  (X-Admin-Token)
   ▼
FastAPI api ──► MinIO  originals/<RUN_ID>/<file_id>/<name>
   │            (S3 API, private bucket, local container)
   ▼
YugabyteDB yb1: files (catalogue: size, sha256, status, keys)
                backup_jobs (PENDING → RUNNING → VERIFIED / FAILED)
   ▲
   │ claim job (lease), re-hash original, copy, re-hash backup
backup-worker-1 ──► MinIO  backups/<RUN_ID>/<file_id>/<name>

loss:    scripts/simulate_loss.py deletes ONLY the original key
restore: POST /files/{id}/restore → copy backup → restored/<RUN_ID>/<file_id>/<name> → re-hash
```

### S3 key layout (one bucket, three prefixes)

| Prefix | Written by | Purpose |
|---|---|---|
| `originals/<RUN_ID>/<file_id>/<name>` | API on upload | the original object |
| `backups/<RUN_ID>/<file_id>/<name>` | backup worker | verified copy |
| `restored/<RUN_ID>/<file_id>/<name>` | restore endpoint | copy recovered from the backup |

`file_id` (UUID) in the key keeps two uploads with the same filename apart; `RUN_ID` separates runs.

### File statuses

`UPLOADED` → (worker verifies backup) `BACKED_UP` → (after restore) `RESTORED`.
Backup job: `PENDING` → `RUNNING` (lease held by a worker) → `VERIFIED`, or back to `PENDING` on error
(max 3 attempts, then `FAILED`).

## Prerequisites

Docker Desktop with Compose, AWS CLI v2 (used only as an S3 client for local MinIO), Git Bash on
Windows (for `source`, `sha256sum`, `cmp`), Python 3 on the host (only used by the demo script to parse JSON).

## Endterm setup (Git Bash, from the repository root)

```bash
cp .env.example .env            # then set RUN_ID, ADMIN_TOKEN, S3_BUCKET, MinIO credentials
set -a; source .env; set +a

# A1 — MinIO and the bucket
docker compose up -d minio
aws s3api create-bucket --bucket "$S3_BUCKET" --endpoint-url http://localhost:9000
aws s3api put-bucket-versioning --bucket "$S3_BUCKET" --endpoint-url http://localhost:9000 \
  --versioning-configuration Status=Enabled          # optional

# A2 — one database node, API, one worker
docker compose up -d yb1
until docker compose exec yb1 postgres/bin/pg_isready -U yugabyte -h yb1; do sleep 2; done
docker compose up --build -d api backup-worker-1
docker compose ps
curl http://localhost:8000/health                    # {"status":"ok","run_id":"<your RUN_ID>"}
```

MinIO console: http://localhost:9001 (credentials from `.env`).

## Endterm demo (A3–A4)

```bash
bash scripts/demo_endterm.sh
```

Upload → catalogue → wait for `BACKED_UP`/`VERIFIED` → independent S3 listing and hash of the backup →
delete only the original → `head-object` fails → restore → `sha256sum` + `cmp` →
`RESTORE TEST PASSED`. The raw output is saved to `evidence/demo_<timestamp>.txt`.
The individual commands are in the lab tutorial (A3, A4).

Step-by-step screenshots of a full re-run (A1–A5, real Git Bash window, 20 Dec 2026) are in
`evidence/screenshots/endterm/` (raw text: `tour_log.txt`) and, with captions, in
`report/Endterm_Screenshots_Appendix_S23068801.pdf`; `report/Endterm_Report_with_Screenshots_S23068801.pdf`
is the endterm report followed by that appendix.

## Endterm test (A5)

```bash
docker compose exec api pytest -q tests/test_integration.py::test_upload_backup_loss_and_restore
```

The other tests in that file exercise wallet features that belong to the final project.

## Main API routes

| Method | Route | Purpose |
|---|---|---|
| GET | `/health` | Check YugabyteDB, MinIO and `RUN_ID` |
| POST | `/files` | Upload a file (≤ 5 MiB, not empty) — needs `X-Admin-Token` |
| GET | `/files` | List catalogue records for the current run |
| GET | `/files/{file_id}` | File metadata + backup-job status |
| GET | `/files/{file_id}/download/{copy_kind}` | Download `original`, `backup` or `restored` |
| POST | `/files/{file_id}/restore` | Restore from a verified backup — needs `X-Admin-Token` |
| POST/GET | `/accounts`, `/transfers`, `/ledger/{id}` | Wallet (final project) |

Errors: missing/wrong token → 401, empty file → 422, > 5 MiB → 413, unknown id → 404,
restore without a verified backup → 409.

## Final project (Part B)

Full deployment from the `final` tag: **[DEPLOYMENT.md](DEPLOYMENT.md)**.

```text
DATABASE_URL=postgresql://yugabyte:yugabyte@yb1:5433,yb2:5433,yb3:5433/yugabyte?target_session_attrs=any&connect_timeout=5
```

```bash
docker compose --profile cluster up -d yb2 yb3                                   # B1
docker compose --profile cluster up -d --build api backup-worker-1 backup-worker-2
docker compose exec api pytest -q tests/test_integration.py                      # B7: 6 passed
```

Final architecture:

```
client ─► FastAPI api ─► YugabyteDB yb1 ┐  accounts, transfers, ledger_entries,
              │          YugabyteDB yb2 ├─ files, backup_jobs  (RF 3, Raft per tablet)
              │          YugabyteDB yb3 ┘
              ▼
            MinIO  originals/ backups/ restored/   (receipts: originals/<RUN_ID>/receipts/<transfer_id>.json)
              ▲
 backup-worker-1, backup-worker-2: generate receipt → claim job (lease) → copy → verify SHA-256
```

Evidence for every step is in `evidence/` — screenshots of a real Git Bash run per part
(`evidence/screenshots/B1_cluster`, `B2_B4_wallet`, `B5_lease_recovery`, `B6_raft_failures`,
`B7_reconcile_tests`, `B8_deployment`, `B9_load`), each with the raw text in `tour_log.txt`,
and `evidence/run_manifest.txt`.

Final report (5 pages + appendix with all screenshots and the manifest):
`report/Final_Report_S23068801.pdf` (and `.docx`); slides: `report/slides/Final_Slides_S23068801.pdf`
(and `.pptx`, with speaker notes). The submission tag is `final`. Its code is commit 4b30916, which was
deployed in B8 from the earlier tag `final-release`; the commits after it add only evidence, report and slides
(`git diff final-release final -- app tests scripts docker-compose.yml Dockerfile requirements.txt .env.example` is empty).

Contribution record (work log, changes vs. the reference, AI assistance): **[CONTRIBUTIONS.md](CONTRIBUTIONS.md)**.

## Changes vs. reference

- **Bug fix — `yb-volume-init` service.** With the pinned image `yugabytedb/yugabyte:2026.1.3.2-b1`
  the database runs as non-root `uid 10001`, but a new Docker named volume is mounted owned by root, so
  `yb1` crashed in a restart loop with `PermissionError: /home/yugabyte/yb_data/conf`. A one-shot
  container now runs `chown -R 10001:100` on the yb1/yb2/yb3 volumes, and every database node starts
  only after it completes (`depends_on: condition: service_completed_successfully`).
- `AWS_DEFAULT_REGION=us-east-1` in `.env.example` and passed to the containers: MinIO ignores the
  region, but the AWS CLI and boto3 refuse to sign requests without one.
- `scripts/demo_endterm.sh`: scripted A3–A4 run that also shows invalid requests failing and saves raw
  evidence.
- `.gitignore` also excludes the demo files (`sample.txt`, `backup-copy.txt`, `restored-copy.txt`,
  `receipt-*.json`, `lease-test.txt`).
- **Bug fix — idempotent replay status (final, B3).** `POST /transfers` is declared with
  `status_code=201`, so a replayed `Idempotency-Key` also answered 201 and
  `test_wallet_transfer_and_idempotency` failed (1 failed, 5 passed). The handler now sets 200 in both
  replay paths (key found up front; key inserted by a concurrent request). Result: 6 passed
  (`evidence/B3_idempotency_status_fix.txt`).
- `.env.example` lists all three SQL endpoints in `DATABASE_URL` (B1) **with `connect_timeout=5`**:
  in B6 a hung (not dead) yb1 made the driver wait forever instead of trying yb2/yb3.
- **Bug fix — yb1 master addresses (B6).** yb1 starts without `--join`, so after a restart yugabyted gave
  its tablet server only `yb1:7100`; with the master leader on another node it never registered.
  The yb1 command now passes `tserver_master_addrs={yb1:7100,yb2:7100,yb3:7100}`
  (`evidence/B6_incident_notes.txt`).
- `DEPLOYMENT.md` documents the full local deployment from the `final` tag (B8).

## Security and integrity rules

- `.env` is git-ignored; only `.env.example` with placeholders is committed.
- The MinIO bucket is private: an unsigned request returns HTTP 403 (see `evidence/A1_minio_bucket.txt`).
- Ports are for local use only; do not expose 5433, 9000, 9001 or 15433 publicly.
- Persistent Docker volumes are not backups; one Docker host is a single point of failure.

## AI assistance

Claude (Anthropic) was used to help set up the repository from the reference tutorial, write the demo
script and draft documentation. I reviewed, ran and can explain every part of the submitted code.
