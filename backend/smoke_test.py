import requests

BASE = "http://127.0.0.1:8000"
print("health:", requests.get(BASE + "/health").json())
print("exercises:", requests.get(BASE + "/exercises").json())
r = requests.post(
    BASE + "/patients",
    json={"patient_id": "DEMO001", "display_name": "أحمد (تجريبي)", "consent": True},
)
print("patient:", r.status_code, r.text)
rep = requests.get(BASE + "/patients/DEMO001/therapist-report")
print("report:", rep.status_code, rep.json())
