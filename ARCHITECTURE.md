# Architecture

```mermaid
flowchart TD
 P[Patient workspace] --> A[FastAPI]
 T[Therapist workspace] --> A
 V[Live camera / uploaded video] --> M[MediaPipe pose estimation]
 M --> E[Motion metrics and keyframes]
 E --> R[Three.js skinned avatar]
 E --> A
 A --> D[(SQLite)]
 A --> T
 T -->|Authorized exercise plans| A
 A --> P
```

- `backend/app/analyzer.py`: recorded-video pose inference and motion analysis.
- `backend/app/live.py`: live frame protocol and pose inference.
- `tools/twin-v32/`: viewer, retargeting, replay orientation, adaptive coach and tests.
- `backend/app/main.py`, `database.py`: API, authorization and persistence.
- `therapist.py`, `care.py`, `evidence.py`: sharing, plans, session summaries and consented detailed evidence.
- `portal.py`, `portal.html`, `portal.js`, `portal.css`: primary role-based web workspace.
- `mobile/`: optional Flutter frontend.

MediaPipe estimates landmarks; geometric angle calculations and state-machine logic estimate exercise repetitions and motion range. The avatar is direction-retargeted, not a patient-specific anatomical scan. Replay rotation is display-only. Live coaching uses adaptive baseline-relative thresholds; these are not therapeutic prescriptions. Detailed evidence is optional and available for new consented recorded sessions; older and live records retain summary metrics. Compare only compatible exercise, side and analysis versions.
