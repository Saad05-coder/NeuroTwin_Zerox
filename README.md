# NeuroTwin | Movement. Connection. Progress.

**Team Zerox · Sheraa 2026 · V4.0**

An offline-first AI rehabilitation-support prototype connecting home exercise observations with therapist review. A conventional camera supplies pose estimates that drive a skinned 3D avatar; patients can review movement and therapists can inspect consented session evidence and assign exercise plans.

![Arabic landing page](docs/screenshots/NeuroTwin_V39_Landing.png)

## Features
- Arabic RTL patient and therapist workspaces with responsive navigation.
- Uploaded-video analysis and observed-motion replay; live camera mirroring and adaptive repetition counting.
- Estimated joint angles, range of motion, repetition timing, tracking coverage and bilateral summaries.
- Optional detailed angle traces, longitudinal comparisons and printable reports.
- Patient-controlled record sharing, exercise assignments and recorded completion tracking.
- Local processing and SQLite storage; no permanent video storage by design.

| Patient workspace | Therapist workspace |
|---|---|
| ![Patient](docs/screenshots/NeuroTwin_V39_Patient.png) | ![Therapist](docs/screenshots/NeuroTwin_V39_Therapist.png) |

Screenshots show the V3.9 interface with illustrative test records, not clinical outcomes.

## Quick start (Ubuntu/Linux)
Install Python 3.12, Git and a modern WebGL-capable browser. Clone this repository, then from its root:

```bash
cd backend
python3.12 -m venv venv
source venv/bin/activate
python -m pip install -r requirements.txt
cd ..
bash start_neurotwin.sh
```

Open **http://127.0.0.1:8080/**. This path assumes the release includes `backend/app/twin_viewer.html` and `backend/app/subject.glb`; otherwise follow [Installation](INSTALLATION.md) to build them. The main V4 workspace does not require Flutter. Initial setup needs internet; runtime is local once assets and dependencies are installed.

Create a test patient in the workspace. For a therapist account, stop the server or use a separate terminal from `backend` with its venv active:

```bash
python create_therapist.py therapist-demo "Demo therapist"
```

Keep the generated access key private. Follow the [user guide](USER_GUIDE.md) for consent, analysis and reports.

## Documentation
[Installation](INSTALLATION.md) · [Architecture](ARCHITECTURE.md) · [User guide](USER_GUIDE.md) · [Privacy](PRIVACY.md) · [Testing](TESTING.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)

## Scope
Research/competition prototype, not a medical device or a clinically validated assessment. Camera-derived measurements are estimates. Live summaries are client-reported; recorded-video inference is server-side. No diagnosis, treatment recommendations or guaranteed clinical outcomes. The optional phone preview requires a laptop on a trusted local network and is not a standalone mobile application.
