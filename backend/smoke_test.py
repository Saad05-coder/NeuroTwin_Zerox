"""Check the running API with an isolated demo profile."""

import os
from uuid import uuid4

import requests

base = os.getenv('NEUROTWIN_BASE_URL', 'http://127.0.0.1:8000').rstrip('/')
patient_id = f'demo-{uuid4().hex[:12]}'
with requests.Session() as client:
    health = client.get(f'{base}/health', timeout=5)
    health.raise_for_status()
    assert health.json()['status'] == 'ok'
    exercises = client.get(f'{base}/exercises', timeout=5)
    exercises.raise_for_status()
    assert len(exercises.json()) == 3
    response = client.post(f'{base}/patients', timeout=5,
                           json={'patient_id': patient_id, 'consent': True})
    response.raise_for_status()
    client.headers.update({'Authorization': f'Bearer {response.json()["access_key"]}'})
    report = client.get(f'{base}/patients/{patient_id}/therapist-report', timeout=5)
    report.raise_for_status()
    assert report.json()['total_sessions'] == 0
    print(f'Health, catalog, protected profile and report passed ({health.json()["version"]}).')
