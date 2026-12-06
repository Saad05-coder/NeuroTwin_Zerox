"""NeuroTwin V3 API: authenticated profiles and temporary video analysis."""
import os
import re
from contextlib import asynccontextmanager
from hashlib import sha256
from hmac import compare_digest
from pathlib import Path
from secrets import token_urlsafe
from tempfile import TemporaryDirectory
from typing import Optional
from fastapi import FastAPI, Depends, UploadFile, File, Form, HTTPException, Header, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, FileResponse, JSONResponse
from sqlalchemy.orm import Session
from sqlalchemy.exc import IntegrityError
from pydantic import BaseModel, Field
from .database import init_db, get_db, Patient, PatientAccess, ExerciseSession
from .analyzer import analyze_video

MAX_UPLOAD_BYTES = 80 * 1024 * 1024
ANALYSIS_VERSION = 'v3-world-1'
ROOT = Path(__file__).resolve().parent

@asynccontextmanager
async def lifespan(app):
    init_db()
    yield

app = FastAPI(title='NeuroTwin API v3', version='0.3.0', lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=os.getenv('NEUROTWIN_ORIGINS','http://localhost:8081,http://127.0.0.1:8081').split(','), allow_methods=['GET','POST'], allow_headers=['Authorization','Content-Type'])

@app.middleware('http')
async def protect(request: Request, call_next):
    if request.url.path == '/analyze':
        length = request.headers.get('content-length')
        if length is not None:
            try:
                if int(length) > MAX_UPLOAD_BYTES + 65536:
                    return JSONResponse({'detail':'حجم الفيديو يتجاوز الحد المسموح.'}, 413)
            except ValueError:
                return JSONResponse({'detail':'حجم الطلب غير صالح.'}, 400)
    response = await call_next(request)
    response.headers['Cache-Control'] = 'no-store'
    return response

EXERCISES = [
    {
        "id": "arm_raise",
        "name": "رفع الذراع الجانبي",
        "target_reps": 5,
        "duration": "30–60 ثانية",
        "description": "ارفع ذراعك ببطء جانبيًا إلى مستوى الكتف أو أعلى ثم أعدها باسترخاء.",
        "steps": [
            "قف أو اجلس باستقامة بمواجهة الكاميرا مع ظهور الجذع والذراع.",
            "ارفع الذراع جانبيًا بهدوء لمدة ثانيتين حتى تصل لمستوى مريح.",
            "أنزل الذراع بتحكم وكرر التمرين بالوتيرة نفسها.",
        ],
    },
    {
        "id": "shoulder_flexion",
        "name": "رفع الذراع للأمام",
        "target_reps": 5,
        "duration": "30–60 ثانية",
        "description": "ارفع الذراع ممدودة للأمام ببطء لتعزيز مرونة مفصل الكتف.",
        "steps": [
            "ابدأ بالذراع مسترخية بجانب الجسم.",
            "ارفع الذراع مستقيمة للأمام بمحاذاة الصدر أو أعلى قليلاً.",
            "أعد الذراع ببطء إلى وضع البداية.",
        ],
    },
    {
        "id": "elbow_flexion",
        "name": "ثني وبسط المرفق",
        "target_reps": 6,
        "duration": "30–45 ثانية",
        "description": "ثني الذراع من المرفق باتجاه الكتف ثم فردها كاملاً لتحسين التحكم الحركي.",
        "steps": [
            "ثبّت الكوع بالقرب من الجذع.",
            "اثنِ الساعد للأعلى باتجاه الكتف ثم فرده بهدوء.",
            "حافظ على سرعة منتظمة دون تأرجح الجسم.",
        ],
    },
]

EXERCISE_MAP = {e["id"]: e for e in EXERCISES}


class PatientIn(BaseModel):
    patient_id: str = Field(min_length=3,max_length=64,pattern=r'^[A-Za-z0-9_-]+$')
    display_name: Optional[str] = Field(default=None,max_length=120)
    consent: bool


def bearer(authorization: Optional[str] = Header(default=None)):
    if authorization is None:
        return None
    match = re.fullmatch(r'Bearer ([A-Za-z0-9_-]{43,90})', authorization)
    if not match:
        raise HTTPException(403,'مفتاح الوصول غير صالح.')
    return match[1]


def digest(key):
    return sha256(key.encode()).hexdigest()


def authorized(db, patient_id, key):
    patient = db.get(Patient,patient_id)
    access = db.get(PatientAccess,patient_id)
    if not patient or not access or not key or not compare_digest(access.key_hash,digest(key)):
        raise HTTPException(403,'لا تملك صلاحية الوصول إلى هذا الملف.')
    if not patient.consent:
        raise HTTPException(403,'الموافقة غير مفعلة.')
    return patient


@app.get('/health')
def health():
    return {'status':'ok','service':'NeuroTwin API v3','version':'0.3.0'}

@app.get('/exercises')
def exercises():
    return EXERCISES

@app.get('/twin',response_class=HTMLResponse)
@app.get('/twin/',response_class=HTMLResponse)
def twin():
    path = ROOT/'twin_viewer.html'
    if not path.is_file() or not path.read_text(encoding='utf-8').lstrip().lower().startswith(('<!doctype html','<html')):
        return HTMLResponse('<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><title>عارض الحركة</title><p>عارض الحركة غير متاح بعد.</p></html>',status_code=503)
    return FileResponse(path,media_type='text/html')

@app.get('/twin/subject.glb')
def model():
    path=ROOT/'subject.glb'
    if not path.is_file():
        raise HTTPException(503,'النموذج الثلاثي الأبعاد غير متاح بعد.')
    return FileResponse(path,media_type='model/gltf-binary')

@app.post('/patients')
def register(payload: PatientIn,key=Depends(bearer),db:Session=Depends(get_db)):
    if not payload.consent:
        raise HTTPException(400,'الموافقة مطلوبة.')
    pid=payload.patient_id
    patient=db.get(Patient,pid)
    if patient:
        patient=authorized(db,pid,key)
        if payload.display_name:
            patient.display_name=payload.display_name.strip()
    else:
        key=key or token_urlsafe(32)
        patient=Patient(id=pid,display_name=payload.display_name,consent=True)
        db.add(patient)
        try:
            db.flush()
            db.add(PatientAccess(patient_id=pid,key_hash=digest(key)))
        except IntegrityError:
            db.rollback()
            raise HTTPException(403,'تعذر إنشاء الملف.')
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(403,'تعذر حفظ الملف.')
    return {'patient_id':pid,'display_name':patient.display_name,'consent':True,'access_key':key,'message':'تم حفظ الملف.'}


def public_result(record):
    return {k:getattr(record,k) for k in ('exercise_id','repetitions','range_of_motion','avg_rep_seconds','data_quality','feedback','side','coverage','analysis_version')} | {'session_id':record.id,'exercise_name':EXERCISE_MAP.get(record.exercise_id,{}).get('name',record.exercise_id),'created_at':record.created_at.isoformat() if record.created_at else None}


def comparison(db,record):
    previous = None
    if record.data_quality == 'good':
        previous=db.query(ExerciseSession).filter_by(patient_id=record.patient_id,exercise_id=record.exercise_id,side=record.side,analysis_version=record.analysis_version,data_quality='good').filter(ExerciseSession.id!=record.id).order_by(ExerciseSession.created_at.desc(),ExerciseSession.id.desc()).first()
    if previous is None:
        return {'has_previous':False,'summary':'لا توجد جلسة سابقة قابلة للمقارنة بجودة رصد كافية.'}
    rd=record.repetitions-previous.repetitions
    rom=round(record.range_of_motion-previous.range_of_motion,1) if record.range_of_motion is not None and previous.range_of_motion is not None else None
    return {'has_previous':True,'previous_session_id':previous.id,'reps_delta':rd,'rom_delta':rom,'summary':f'فرق التكرارات: {rd:+d}.'+(f' فرق مدى الحركة المقدّر: {rom:+.1f}°.' if rom is not None else '')}

@app.post('/analyze')
def analyze(patient_id:str=Form(...),exercise_id:str=Form(...),consent:bool=Form(...),video:UploadFile=File(...),key=Depends(bearer),db:Session=Depends(get_db),save_evidence:bool=Form(False)):
    try:
        if not consent or exercise_id not in EXERCISE_MAP:
            raise HTTPException(400,'تحقق من الموافقة والتمرين.')
        authorized(db,patient_id,key)
        suffix=Path(video.filename or '').suffix.lower()
        if suffix not in ('.mp4','.mov','.avi'):
            raise HTTPException(415,'صيغة الفيديو غير مدعومة.')
        with TemporaryDirectory(prefix='neurotwin-') as folder:
            path=Path(folder)/('clip'+suffix)
            count=0
            with path.open('wb') as out:
                while chunk:=video.file.read(1024*1024):
                    count+=len(chunk)
                    if count>MAX_UPLOAD_BYTES:
                        raise HTTPException(413,'حجم الفيديو يتجاوز الحد المسموح.')
                    out.write(chunk)
            if count<1024:
                raise HTTPException(400,'الفيديو صغير جدًا.')
            try:
                result=analyze_video(path,exercise_id)
            except ValueError as exc:
                raise HTTPException(422,str(exc)) from exc
    finally:
        video.file.close()
    record=ExerciseSession(patient_id=patient_id,exercise_id=exercise_id,analysis_version=ANALYSIS_VERSION,**{k:result[k] for k in ('repetitions','range_of_motion','avg_rep_seconds','data_quality','feedback','side','coverage')})
    db.add(record)
    db.flush()
    comp=comparison(db,record)
    if save_evidence:
        from .evidence import store_evidence
        store_evidence(db,record,result)
    db.commit()
    db.refresh(record)
    return {**result,**public_result(record),'patient_id':patient_id,'target_reps':EXERCISE_MAP[exercise_id]['target_reps'],'comparison':comp,'notice':'مؤشرات تقديرية وليست تشخيصًا طبيًا. لا يُحتفظ بالفيديو بعد المعالجة.'}

@app.post('/demo/analyze')
def demo():
    path=ROOT/'demo.avi'
    if not path.is_file():
        raise HTTPException(503,'الفيديو التجريبي غير متاح بعد.')
    try:
        result=analyze_video(path,'arm_raise')
    except ValueError as exc:
        raise HTTPException(422,str(exc)) from exc
    result['motion']['source']='synthetic_video'
    return {**result,'exercise_id':'arm_raise','exercise_name':EXERCISE_MAP['arm_raise']['name'],'target_reps':5,'comparison':{'has_previous':False,'summary':'عرض تجريبي غير محفوظ.'},'notice':'فيديو اصطناعي للعرض وليس نتيجة مريض.'}

@app.get('/patients/{patient_id}/sessions')
def sessions(patient_id:str,key=Depends(bearer),db:Session=Depends(get_db)):
    authorized(db,patient_id,key)
    return [public_result(r) for r in db.query(ExerciseSession).filter_by(patient_id=patient_id).order_by(ExerciseSession.created_at.desc(),ExerciseSession.id.desc()).all()]

@app.get('/patients/{patient_id}/therapist-report')
def report(patient_id:str,key=Depends(bearer),db:Session=Depends(get_db)):
    patient=authorized(db,patient_id,key)
    rows=db.query(ExerciseSession).filter_by(patient_id=patient_id).order_by(ExerciseSession.created_at.desc(),ExerciseSession.id.desc()).all()
    lines=['تقرير NeuroTwin للتأهيل المنزلي',f'المريض: {patient.display_name or patient.id}',f'عدد الجلسات: {len(rows)}']
    for r in rows[:20]:
        side={'left':'يسار','right':'يمين'}.get(r.side,'غير محدد')
        lines.append(f"{EXERCISE_MAP.get(r.exercise_id,{}).get('name',r.exercise_id)} | {side} | {r.repetitions} تكرار | مدى تقديري {r.range_of_motion if r.range_of_motion is not None else '—'}° | جودة {'جيدة' if r.data_quality=='good' else 'محدودة'}")
    lines.append('مؤشرات مساعدة لا تُعد تشخيصًا ولا بديلًا عن أخصائي التأهيل.')
    return {'patient_id':patient_id,'total_sessions':len(rows),'total_reps':sum(r.repetitions for r in rows),'shareable_text':'\n'.join(lines)}

from .live import router as live_router
app.include_router(live_router)

from .therapist import router as therapist_router
app.include_router(therapist_router)

from .care import router as care_router
app.include_router(care_router)

from .portal import router as portal_router
app.include_router(portal_router)

from .evidence import router as evidence_router
app.include_router(evidence_router)
