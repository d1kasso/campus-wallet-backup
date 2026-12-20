# Contribution record

Individual project for CSS4004 Distributed and Cloud Computing.
Student: Almazuly Dias (S23068801) · RUN_ID `CWFB-S23068801-RUN01` · submission tag `final`.

## 1. Where the code comes from

The application code is the course reference implementation from the lab document
(`CSS4004_Campus_Wallet_Backup_Recovery_Full_Lab.docx`, Part C); I did not write it from scratch.
A line-by-line comparison with the document gives:

| File | Lines found in the lab document |
|---|---|
| `app/config.py`, `app/db.py`, `app/storage.py` | all |
| `app/main.py` | 217 / 225 (the rest: the 200-on-replay fix, line wraps) |
| `app/worker.py` | 99 / 102 |
| `app/schema.sql` | 50 / 53 |
| `tests/test_integration.py` | 74 / 75 |
| `scripts/load_transfers.py`, `scripts/simulate_loss.py`, `Dockerfile`, `requirements.txt` | all |
| `docker-compose.yml` | 60 / 81 (added: `yb-volume-init`, yb1 master addresses) |

Our own files: `scripts/demo_endterm.sh`, `DEPLOYMENT.md`, the report, slides and everything in `evidence/`.
The work was to deploy the reference, run every step of Part A and Part B on my machine, fix what
did not work (section 3), and record real evidence.

## 2. Work log

The dates come from the Git history (`git log`). Most of the work happened on two days, 6 and 20 December.

| Date | What was done | Commits |
|---|---|---|
| 6 Dec 2026 | Repository set up from the reference. The pinned YugabyteDB image crashed on start, so I diagnosed and fixed the volume ownership. Ran the endterm A1–A5 and saved the evidence. Wrote the endterm report (2 pages) and 5 slides. | `98f4d3c` … `daea408` (13 commits), tag `endterm` |
| 7 Dec 2026 | Kept a personal study guide out of the repository. | `5b97b80` |
| ~10 Dec 2026 | Endterm pre-defense: live demo of upload → backup → loss → restore. | — |
| 20 Dec 2026 | Re-ran the endterm with step-by-step screenshots, because the teacher asked for a report with screenshots. Ran the final B1–B9 on a three-node cluster with screenshots and raw logs. Fixed three problems found during the runs (section 3). Deployed from a clean clone of the tag, ran the load test, and created the run manifest. Wrote the final report and 12 slides, then aligned them with the Canvas deliverables. | `5e765fb` … `085a40c` (14 commits), tags `final-release`, `final` |

## 3. Changes vs. the reference and how they were found

| # | Problem | How it was found | Fix | Commit |
|---|---|---|---|---|
| 1 | yb1 crashed in a restart loop with `PermissionError`: the image runs as uid 10001, but a new volume is owned by root. | The first `docker compose up` on 6 Dec. | One-shot `yb-volume-init` container runs `chown` before the DB nodes start. | `9a6bccc` |
| 2 | Replaying an idempotency key returned 201 Created. The reference's own test expected 200 and failed (5 passed, 1 failed). | Running the full test suite in B3. | A replay and a concurrent duplicate now return 200; 6 passed. | `0f694b3` |
| 3 | After the two-node outage, yb1's SQL accepted TCP but hung. Without a connect timeout the driver never tried yb2/yb3, and `/health` stayed 503. | B6 recovery. | `connect_timeout=5` in the multi-host `DATABASE_URL` (`.env.example`). | `f871e92` |
| 4 | After a restart, yb1's tablet server knew only master `yb1:7100`. With the master leader on yb2 it never registered. | B6 recovery, after fix 3. | The yb1 command passes all three master addresses; re-tested. | `f7c7f89` |

Details: `evidence/B3_idempotency_status_fix.txt` and `evidence/B6_incident_notes.txt`.

## 4. AI assistance

The application code comes from the course lab document (Part C). I worked with Claude (Anthropic,
Claude Code) as an assistant in my own terminal session on my machine. We went through the
deployment and the B1–B9 experiments together: Claude executed the commands and recorded the
screenshots under my direction. When something failed (the YugabyteDB volume crash, the 201 replay,
the hung yb1 node, yb1's master address), we analysed the cause together and I chose the fix.
Claude drafted the report, slides and documentation, and I checked every result against the raw
output. I ran the endterm demo live myself and will run the final demonstration myself. I am
responsible for every result submitted. Commits prepared with Claude carry a `Co-Authored-By: Claude` line.

All numbers in the report and slides come from my own runs (`evidence/run_manifest.txt`), not from
examples or other runs.

## 5. What I can do myself at the defense

- Explain every file and design decision:
  - atomic transfer with row locks;
  - idempotency key;
  - deterministic receipt;
  - lease and fencing;
  - Raft majority;
  - multi-host failover.
- Make small changes to the code live.
- Repeat the demonstration on the running stack: transfer → retry → receipt → backup → worker crash →
  DB node failure → redeploy.
