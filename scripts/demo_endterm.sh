#!/usr/bin/env bash
# Endterm demo: upload -> catalogue -> verified backup -> loss -> restore -> hash proof.
# Runs the lab commands A3-A4 in order and saves the raw output to evidence/.
# Usage (Git Bash or Linux/macOS shell, from the repository root):
#   bash scripts/demo_endterm.sh
set -euo pipefail

set -a; source .env; set +a
EP=http://localhost:9000
OUT="evidence/demo_$(date +%Y%m%d_%H%M%S).txt"
mkdir -p evidence
exec > >(tee "$OUT") 2>&1

step() { printf '\n========== %s ==========\n' "$*"; }

step "0. Health (RUN_ID must be $RUN_ID)"
curl -s http://localhost:8000/health; echo

step "A3. Upload sample.txt"
printf 'Campus recovery evidence for %s\n' "$RUN_ID" > sample.txt
UPLOAD=$(curl -s -X POST 'http://localhost:8000/files?owner_name=student-S23068801' \
  -H "X-Admin-Token: $ADMIN_TOKEN" -F 'file=@sample.txt')
echo "$UPLOAD"
FILE_ID=$(python -c 'import json,sys; print(json.loads(sys.argv[1])["file_id"])' "$UPLOAD")
echo "FILE_ID=$FILE_ID"

step "A3. Invalid requests fail clearly"
echo -n "no token      -> "; curl -s -o /dev/null -w '%{http_code}\n' -X POST http://localhost:8000/files -F 'file=@sample.txt'
: > empty.txt
echo -n "empty file    -> "; curl -s -w ' %{http_code}\n' -X POST http://localhost:8000/files -H "X-Admin-Token: $ADMIN_TOKEN" -F 'file=@empty.txt'
rm -f empty.txt
echo -n "unknown file  -> "; curl -s -w ' %{http_code}\n' "http://localhost:8000/files/00000000-0000-0000-0000-000000000000"

step "A3. Wait for BACKED_UP / VERIFIED"
for _ in $(seq 1 30); do
  DETAILS=$(curl -s "http://localhost:8000/files/$FILE_ID")
  echo "$DETAILS" | grep -q '"status":"BACKED_UP"' && break
  sleep 1
done
echo "$DETAILS"
docker compose logs --tail=5 backup-worker-1

step "A3. Independent S3 check: original vs backup"
aws s3 ls "s3://$S3_BUCKET/originals/$RUN_ID/$FILE_ID/" --recursive --endpoint-url $EP
aws s3 ls "s3://$S3_BUCKET/backups/$RUN_ID/$FILE_ID/" --recursive --endpoint-url $EP
aws s3 cp "s3://$S3_BUCKET/backups/$RUN_ID/$FILE_ID/sample.txt" backup-copy.txt --endpoint-url $EP --only-show-errors
sha256sum sample.txt backup-copy.txt

step "A4. Delete ONLY the original"
ORIGINAL_KEY=$(aws s3api list-objects-v2 --bucket "$S3_BUCKET" --endpoint-url $EP \
  --prefix "originals/$RUN_ID/$FILE_ID/" --query 'Contents[0].Key' --output text)
echo "ORIGINAL_KEY=$ORIGINAL_KEY"
docker compose exec -T api python scripts/simulate_loss.py "$ORIGINAL_KEY"
echo "head-object on the original (must fail):"
aws s3api head-object --bucket "$S3_BUCKET" --key "$ORIGINAL_KEY" --endpoint-url $EP || echo "-> original is gone"

step "A4. Restore from the verified backup"
curl -s -X POST "http://localhost:8000/files/$FILE_ID/restore" -H "X-Admin-Token: $ADMIN_TOKEN"; echo
curl -s -L "http://localhost:8000/files/$FILE_ID/download/restored" -o restored-copy.txt
curl -s "http://localhost:8000/files/$FILE_ID"; echo
sha256sum sample.txt backup-copy.txt restored-copy.txt
cmp sample.txt restored-copy.txt && echo 'RESTORE TEST PASSED'

echo; echo "Saved to $OUT"
