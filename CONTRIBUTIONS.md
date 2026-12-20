# Contribution record

Individual project for CSS4004 Distributed and Cloud Computing.
Student: Almazuly Dias (S23068801) · RUN_ID `CWFB-S23068801-RUN01` · submission tag `final`.

## 1. Where the code comes from

The application code is the course reference implementation from the lab tutorial (Part C):
`app/main.py`, `app/worker.py`, the schema, `tests/test_integration.py`, `scripts/` and the Compose file.
I did not write it from scratch. My work was to deploy it, run every step of Part A and Part B on my
own machine, find and fix what did not work, and record real evidence. Section 3 lists every change I
made to the reference code.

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

I used Claude (Anthropic) through Claude Code throughout the project. It did a large part of the
hands-on work:
- set up the repository from the reference;
- ran the commands and experiments;
- wrote the scripts that drive the terminal and take the screenshots;
- diagnosed the failures in section 3;
- drafted the report, slides and documentation.

Commits it prepared carry a `Co-Authored-By: Claude` line.

My part:
- I chose what to do and in what order;
- I decided which fixes to keep;
- I checked the results against the raw output;
- I ran the endterm demo live myself;
- I am responsible for every result submitted.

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
