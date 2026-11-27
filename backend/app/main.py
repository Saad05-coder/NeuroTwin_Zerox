from contextlib import asynccontextmanager
from typing import Optional
from fastapi import FastAPI, Depends, UploadFile, File, Form, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session
from sqlalchemy import desc
from pydantic import BaseModel, Field

from .database import init_db, get_db, Patient, ExerciseSession
from .analyzer import analyze_video


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    yield


app = FastAPI(
    title="NeuroTwin API",
    version="0.2.0",
    description="Prototype API for Parkinson's home rehabilitation movement indicators. Not for medical diagnosis.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

EXERCISES = [
    {
        "id": "arm_raise",
        "name": "رفع الذراع الجانبي",
        "target_reps": 5,
        "duration": "30–60 ثانية",
        "description": "ارفع ذراعك ببطء إلى أعلى مستوى الكتف أو فوقه ثم أعدها بهدوء إلى جانب الجسم.",
        "instructions": "ضع الهاتف ثابتًا على مستوى الصدر بحيث يظهر الجذع والذراع كاملين. نفّذ الحركة ببطء وضمن حدود الراحة.",
        "steps": [
            "قف أو اجلس باستقامة أمام الكاميرا مع إظهار الجذع والذراع كاملين.",
            "ارفع الذراع ببطء للأعلى لمدة ثانيتين حتى تتجاوز مستوى الكتف.",
            "أنزل الذراع بهدوء إلى وضع البداية وكرّر الحركة بانتظام.",
        ],
    },
    {
        "id": "shoulder_flexion",
        "name": "رفع الذراع للأمام",
        "target_reps": 5,
        "duration": "30–60 ثانية",
        "description": "حركة رفع الذراع للأمام بمدى مريح لتعزيز مرونة الكتف والتحكم الحركي.",
        "instructions": "اجلس أو قف بزاوية واضحة للكاميرا واجعل الكتف والمرفق والرسغ ظاهرين طوال التمرين.",
        "steps": [
            "ابدأ والذراع ممدودة بجانب الجسم باسترخاء.",
            "ارفع الذراع مستقيمة للأمام ببطء دون إجهاد الكتف.",
            "أعد الذراع للأسفل بتحكم كامل قبل بدء التكرار التالي.",
        ],
    },
]

EXERCISE_MAP = {item["id"]: item for item in EXERCISES}


class PatientIn(BaseModel):
    patient_id: str = Field(min_length=3, max_length=64, pattern=r"^[A-Za-z0-9_-]+$")
    display_name: Optional[str] = Field(default=None, max_length=120)
    consent: bool


@app.get("/health")
def health():
    return {"status": "ok", "service": "NeuroTwin API", "version": "0.2.0"}


@app.get("/exercises")
def exercises():
    return EXERCISES


@app.post("/patients")
def create_patient(payload: PatientIn, db: Session = Depends(get_db)):
    if not payload.consent:
        raise HTTPException(400, "يجب الموافقة على معالجة بيانات النموذج التجريبي.")
    patient = db.get(Patient, payload.patient_id)
    if patient:
        patient.consent = True
        if payload.display_name:
            patient.display_name = payload.display_name.strip()
    else:
        patient = Patient(
            id=payload.patient_id,
            display_name=payload.display_name.strip() if payload.display_name else None,
            consent=True,
        )
        db.add(patient)
    db.commit()
    return {
        "patient_id": patient.id,
        "display_name": patient.display_name,
        "consent": patient.consent,
        "message": "تم حفظ الملف التجريبي والموافقة بنجاح.",
    }


def _compute_comparison(current: ExerciseSession, previous: Optional[ExerciseSession]) -> dict:
    if previous is None:
        return {
            "has_previous": False,
            "reps_delta": None,
            "rom_delta": None,
            "summary": "هذه أول جلسة مسجلة لهذا التمرين؛ ستُستخدم كمرجع للمقارنة في الجلسات القادمة.",
        }
    reps_delta = current.repetitions - previous.repetitions
    rom_delta = None
    if current.range_of_motion is not None and previous.range_of_motion is not None:
        rom_delta = round(current.range_of_motion - previous.range_of_motion, 1)

    reps_txt = f"{'+' if reps_delta > 0 else ''}{reps_delta} تكرار"
    rom_txt = (
        f"{'+' if rom_delta > 0 else ''}{rom_delta}° في مدى الحركة"
        if rom_delta is not None
        else "مدى الحركة غير متاح للمقارنة"
    )
    return {
        "has_previous": True,
        "previous_session_id": previous.id,
        "previous_repetitions": previous.repetitions,
        "previous_range_of_motion": previous.range_of_motion,
        "reps_delta": reps_delta,
        "rom_delta": rom_delta,
        "summary": f"مقارنة بالجلسة السابقة: {reps_txt}، و{rom_txt}.",
    }


@app.post("/analyze")
async def analyze(
    patient_id: str = Form(...),
    exercise_id: str = Form(...),
    consent: bool = Form(...),
    video: UploadFile = File(...),
    db: Session = Depends(get_db),
):
    if not consent:
        raise HTTPException(400, "الموافقة مطلوبة قبل تحليل الفيديو.")
    if exercise_id not in EXERCISE_MAP:
        raise HTTPException(400, "التمرين المختار غير موجود.")

    patient = db.get(Patient, patient_id)
    if not patient or not patient.consent:
        raise HTTPException(400, "أنشئ ملف المريض وسجل الموافقة أولًا.")

    allowed = {"video/mp4", "video/quicktime", "video/x-msvideo", "application/octet-stream"}
    if video.content_type not in allowed and not (video.filename or "").lower().endswith(
        (".mp4", ".mov", ".avi")
    ):
        raise HTTPException(415, "صيغة الفيديو غير مدعومة. استخدم MP4 أو MOV أو AVI.")

    content = await video.read()
    if len(content) < 1024:
        raise HTTPException(400, "ملف الفيديو فارغ أو صغير جدًا.")
    if len(content) > 80 * 1024 * 1024:
        raise HTTPException(413, "حجم الفيديو يتجاوز 80 ميجابايت.")

    try:
        result = analyze_video(content, exercise_id=exercise_id)
    except ValueError as exc:
        raise HTTPException(422, str(exc))

    previous = (
        db.query(ExerciseSession)
        .filter_by(patient_id=patient_id, exercise_id=exercise_id)
        .order_by(desc(ExerciseSession.created_at), desc(ExerciseSession.id))
        .first()
    )

    record = ExerciseSession(
        patient_id=patient_id,
        exercise_id=exercise_id,
        repetitions=result["repetitions"],
        range_of_motion=result["range_of_motion"],
        avg_rep_seconds=result.get("avg_rep_seconds"),
        data_quality=result["data_quality"],
        feedback=result["feedback"],
    )
    db.add(record)
    db.commit()
    db.refresh(record)

    comparison = _compute_comparison(record, previous)
    ex_info = EXERCISE_MAP[exercise_id]

    return {
        "session_id": record.id,
        "patient_id": patient_id,
        "exercise_id": exercise_id,
        "exercise_name": ex_info["name"],
        "target_reps": ex_info["target_reps"],
        "repetitions": record.repetitions,
        "range_of_motion": record.range_of_motion,
        "avg_rep_seconds": record.avg_rep_seconds,
        "data_quality": record.data_quality,
        "feedback": record.feedback,
        "valid_frames": result["valid_frames"],
        "comparison": comparison,
        "notice": "مؤشرات تجريبية وليست تقييمًا أو تشخيصًا طبيًا. تم حذف الفيديو فور التحليل.",
    }


@app.get("/patients/{patient_id}/sessions")
def sessions(patient_id: str, db: Session = Depends(get_db)):
    if not db.get(Patient, patient_id):
        raise HTTPException(404, "المريض غير موجود.")
    rows = (
        db.query(ExerciseSession)
        .filter_by(patient_id=patient_id)
        .order_by(desc(ExerciseSession.created_at), desc(ExerciseSession.id))
        .all()
    )
    return [
        {
            "session_id": r.id,
            "exercise_id": r.exercise_id,
            "exercise_name": EXERCISE_MAP.get(r.exercise_id, {}).get("name", r.exercise_id),
            "repetitions": r.repetitions,
            "range_of_motion": r.range_of_motion,
            "avg_rep_seconds": r.avg_rep_seconds,
            "data_quality": r.data_quality,
            "feedback": r.feedback,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        }
        for r in rows
    ]


@app.get("/patients/{patient_id}/therapist-report")
def therapist_report(patient_id: str, db: Session = Depends(get_db)):
    """Generates a consent-verified summary report ready to share with a physical therapist."""
    patient = db.get(Patient, patient_id)
    if not patient:
        raise HTTPException(404, "المريض غير موجود.")
    if not patient.consent:
        raise HTTPException(403, "لا يمكن مشاركة التقرير دون موافقة المريض.")

    rows = (
        db.query(ExerciseSession)
        .filter_by(patient_id=patient_id)
        .order_by(desc(ExerciseSession.created_at), desc(ExerciseSession.id))
        .all()
    )
    total_sessions = len(rows)
    total_reps = sum(r.repetitions for r in rows)
    roms = [r.range_of_motion for r in rows if r.range_of_motion is not None]
    avg_rom = round(sum(roms) / len(roms), 1) if roms else None
    best_rom = round(max(roms), 1) if roms else None

    latest = rows[0] if rows else None
    report_lines = [
        f"تقرير متابعة التمارين المنزلية — NeuroTwin (نموذج تجريبي)",
        f"المريض: {patient.display_name or patient.id} ({patient.id})",
        f"إجمالي الجلسات المسجلة: {total_sessions} | إجمالي التكرارات: {total_reps}",
        f"متوسط مدى الحركة: {avg_rom if avg_rom is not None else 'غير متاح'}° | أعلى مدى حركة: {best_rom if best_rom is not None else 'غير متاح'}°",
    ]
    if latest:
        ex_name = EXERCISE_MAP.get(latest.exercise_id, {}).get("name", latest.exercise_id)
        report_lines.append(
            f"آخر جلسة ({ex_name}): {latest.repetitions} تكرارات، مدى {latest.range_of_motion or 'غير متاح'}°، جودة التتبع: {latest.data_quality}"
        )
    report_lines.append("ملاحظة: مؤشرات حركية أولية للمتابعة بين الجلسات وليست تشخيصًا طبيًا.")

    return {
        "patient_id": patient.id,
        "display_name": patient.display_name,
        "total_sessions": total_sessions,
        "total_reps": total_reps,
        "average_rom": avg_rom,
        "best_rom": best_rom,
        "shareable_text": "\n".join(report_lines),
    }
