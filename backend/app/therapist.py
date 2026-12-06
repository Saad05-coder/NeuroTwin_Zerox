"""Local prototype: scoped, revocable patient-to-therapist read access."""
from pathlib import Path
from datetime import datetime, timezone
from hmac import compare_digest
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy import Column, String, ForeignKey, DateTime
from sqlalchemy.orm import Session
from .database import Base, get_db, Patient, ExerciseSession
from .main import bearer, digest, authorized, public_result

router = APIRouter()
ID_PATTERN = r'^[A-Za-z0-9_-]+$'

class Therapist(Base):
    __tablename__ = 'therapists'
    id = Column(String(64), primary_key=True)
    name = Column(String(120), nullable=False)
    key_hash = Column(String(64), nullable=False)

class TherapistGrant(Base):
    __tablename__ = 'therapist_grants'
    patient_id = Column(String(64), ForeignKey('patients.id'), primary_key=True)
    therapist_id = Column(String(64), ForeignKey('therapists.id'), primary_key=True)
    created_at = Column(DateTime, default=lambda: datetime.now(timezone.utc))

class GrantInput(BaseModel):
    therapist_id: str = Field(min_length=3, max_length=64, pattern=ID_PATTERN)
    allow: bool


def therapist_auth(therapist_id, key, db):
    t = db.get(Therapist, therapist_id)
    if not t or not key or not compare_digest(t.key_hash, digest(key)):
        raise HTTPException(403, 'بيانات دخول الأخصائي غير صالحة.')
    return t

@router.get('/therapist/', include_in_schema=False)
def dashboard():
    return FileResponse(Path(__file__).with_name('therapist_dashboard.html'), media_type='text/html', headers={'Cache-Control':'no-store', 'Referrer-Policy':'no-referrer', 'X-Frame-Options':'DENY','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"})

@router.get('/therapist/ui.js', include_in_schema=False)
def script():
    return FileResponse(Path(__file__).with_name('therapist_dashboard.js'), media_type='application/javascript')

@router.get('/therapist/ui.css', include_in_schema=False)
def style():
    return FileResponse(Path(__file__).with_name('therapist_dashboard.css'), media_type='text/css')

@router.get('/patients/{patient_id}/therapist-access')
def grants(patient_id: str, key=Depends(bearer), db: Session=Depends(get_db)):
    authorized(db, patient_id, key)
    rows = db.query(TherapistGrant, Therapist).join(Therapist, Therapist.id == TherapistGrant.therapist_id).filter(TherapistGrant.patient_id == patient_id).all()
    return [{'therapist_id':t.id, 'name':t.name} for _, t in rows]

@router.post('/patients/{patient_id}/therapist-access')
def change_grant(patient_id: str, data: GrantInput, key=Depends(bearer), db: Session=Depends(get_db)):
    authorized(db, patient_id, key)
    row = db.get(TherapistGrant, (patient_id, data.therapist_id))
    if data.allow:
        if not db.get(Therapist, data.therapist_id):
            raise HTTPException(404, 'الأخصائي غير موجود.')
        if not row:
            db.merge(TherapistGrant(patient_id=patient_id, therapist_id=data.therapist_id))
    elif row:
        # Connected care consent must not survive a revoked sharing grant.
        from .care import CarePermission, ExercisePlan
        permission = db.get(CarePermission, (patient_id, data.therapist_id))
        if permission: db.delete(permission)
        for plan in db.query(ExercisePlan).filter_by(patient_id=patient_id, therapist_id=data.therapist_id, active=True): plan.active=False
        db.delete(row)
    db.commit()
    return {'therapist_id':data.therapist_id, 'allowed':data.allow}

@router.get('/therapists/{therapist_id}/patients')
def roster(therapist_id: str, key=Depends(bearer), db: Session=Depends(get_db)):
    t = therapist_auth(therapist_id, key, db)
    rows = db.query(Patient).join(TherapistGrant, TherapistGrant.patient_id == Patient.id).filter(TherapistGrant.therapist_id == t.id, Patient.consent.is_(True)).order_by(Patient.id).all()
    return {'therapist_name':t.name, 'patients':[{'id':p.id,'name':p.display_name or p.id} for p in rows]}

@router.get('/therapists/{therapist_id}/patients/{patient_id}/progress')
def progress(therapist_id: str, patient_id: str, key=Depends(bearer), db: Session=Depends(get_db)):
    therapist_auth(therapist_id, key, db)
    p = db.get(Patient, patient_id)
    if not p or not p.consent or not db.get(TherapistGrant,(patient_id,therapist_id)):
        raise HTTPException(403, 'لا توجد موافقة على مشاركة هذا الملف.')
    q = db.query(ExerciseSession).filter_by(patient_id=patient_id)
    total = q.count()
    rows = q.order_by(ExerciseSession.created_at.desc(), ExerciseSession.id.desc()).limit(200).all()
    return {'patient':{'id':p.id,'name':p.display_name or p.id}, 'total_sessions':total, 'sessions':[public_result(r) for r in rows], 'truncated':total>200, 'notice':'مؤشرات تقديرية مساعدة لا تُعد تشخيصًا أو بديلًا عن الأخصائي.'}
