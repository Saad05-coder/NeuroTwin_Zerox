#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/backend"
if [[ ! -x venv/bin/python ]]; then echo 'Missing backend/venv; follow project setup.' >&2; exit 1; fi
printf '\nNeuroTwin: http://127.0.0.1:8080/\nCtrl+C to stop.\n\n'
exec venv/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8080 --ws-max-size 262144
