"""Local connected-care prototype. Live metrics are client-reported, never clinical evidence."""
from pathlib import Path
from typing import Literal
from uuid import UUID, uuid4
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field, ConfigDict
from sqlalchemy import Column, String, Integer, ForeignKey, Boolean, DateTime
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from .database import Base, get_db, Patient, ExerciseSession
from .main import bearer, authorized, public_result, EXERCISE_MAP
from .therapist import TherapistGrant, Therapist, therapist_auth
router=APIRouter()
ROOT=Path(__file__).parent
class CarePermission(Base):
    __tablename__='care_permissions'
    patient_id=Column(String(64),ForeignKey('patients.id'),primary_key=True)
    therapist_id=Column(String(64),ForeignKey('therapists.id'),primary_key=True)
class ExercisePlan(Base):
    __tablename__='exercise_plans'
    id=Column(String(36),primary_key=True)
    patient_id=Column(String(64),ForeignKey('patients.id'),nullable=False,index=True)
    therapist_id=Column(String(64),ForeignKey('therapists.id'),nullable=False)
    exercise_id=Column(String(64),nullable=False)
    side=Column(String(10),nullable=False)
    target=Column(Integer,nullable=False)
    sessions=Column(Integer,nullable=False)
    active=Column(Boolean,nullable=False,default=True)
    created_at=Column(DateTime,default=lambda:datetime.now(timezone.utc))
class LiveReceipt(Base):
    __tablename__='live_receipts'
    id=Column(String(36),primary_key=True)
    patient_id=Column(String(64),ForeignKey('patients.id'),nullable=False,index=True)
    session_id=Column(Integer,ForeignKey('sessions.id'),nullable=False,unique=True)
    plan_id=Column(String(36),ForeignKey('exercise_plans.id'),nullable=True)
    completed=Column(Boolean,nullable=False)
class Strict(BaseModel):
    model_config=ConfigDict(extra='forbid',allow_inf_nan=False)
class Permission(Strict):
    therapist_id:str=Field(min_length=3,max_length=64,pattern=r'^[A-Za-z0-9_-]+$')
    allow:bool
class PlanInput(Strict):
    exercise_id:Literal['arm_raise','shoulder_flexion','elbow_flexion']
    side:Literal['left','right']
    target:int=Field(ge=1,le=30,strict=True)
    sessions:int=Field(ge=1,le=30,strict=True)
class LiveInput(Strict):
    receipt_id:UUID
    plan_id:UUID|None=None
    exercise_id:Literal['arm_raise','shoulder_flexion','elbow_flexion']
    side:Literal['left','right']
    repetitions:int=Field(ge=1,le=30,strict=True)
    target:int=Field(ge=1,le=30,strict=True)
    rom:float|None=Field(default=None,ge=0,le=180)
    pace:float|None=Field(default=None,gt=0,le=300)
    coverage:float=Field(ge=0,le=1)
    elapsed:float=Field(gt=0,le=310)
    sensitivity:Literal['standard','30','40','60']
    consent:Literal[True]

def permitted(db,pid,tid):
    p=db.get(Patient,pid)
    return bool(p and p.consent and db.get(TherapistGrant,(pid,tid)) and db.get(CarePermission,(pid,tid)))
def plan_dict(db,p):
    count=db.query(LiveReceipt).filter_by(plan_id=p.id,completed=True).count()
    return {'id':p.id,'exercise_id':p.exercise_id,'exercise_name':EXERCISE_MAP[p.exercise_id]['name'],'side':p.side,'target':p.target,'sessions':p.sessions,'completed':count,'active':p.active,'therapist_id':p.therapist_id}
def require_plan_access(db,pid,tid,key):
    therapist_auth(tid,key,db)
    if not permitted(db,pid,tid):raise HTTPException(403,'الموافقة على الخطط غير مفعلة.')
@router.get('/care/',include_in_schema=False)
def home():
    return FileResponse(ROOT/'care.html',headers={'Content-Security-Policy':"default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",'Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'})
@router.get('/care/ui.js',include_in_schema=False)
def js():return FileResponse(ROOT/'care.js',media_type='application/javascript')
@router.get('/care/ui.css',include_in_schema=False)
def css():return FileResponse(ROOT/'care.css',media_type='text/css')
@router.get('/patients/{pid}/care')
def patient_care(pid:str,key=Depends(bearer),db:Session=Depends(get_db)):
    authorized(db,pid,key)
    grants=db.query(TherapistGrant).filter_by(patient_id=pid).all()
    plans=db.query(ExercisePlan).filter_by(patient_id=pid,active=True).order_by(ExercisePlan.created_at.desc()).all()
    return {'permissions':[{'therapist_id':g.therapist_id,'allowed':permitted(db,pid,g.therapist_id)} for g in grants],'plans':[plan_dict(db,p) for p in plans if permitted(db,pid,p.therapist_id)]}
@router.post('/patients/{pid}/care-permission')
def permission(pid:str,data:Permission,key=Depends(bearer),db:Session=Depends(get_db)):
    authorized(db,pid,key)
    row=db.get(CarePermission,(pid,data.therapist_id))
    if data.allow:
        if not db.get(TherapistGrant,(pid,data.therapist_id)):raise HTTPException(403,'شارك ملفك أولًا مع الأخصائي.')
        if not row:db.merge(CarePermission(patient_id=pid,therapist_id=data.therapist_id))
    else:
        if row:db.delete(row)
        for p in db.query(ExercisePlan).filter_by(patient_id=pid,therapist_id=data.therapist_id,active=True):p.active=False
    db.commit();return {'allowed':data.allow}
@router.get('/therapists/{tid}/patients/{pid}/plans')
def plans(tid:str,pid:str,key=Depends(bearer),db:Session=Depends(get_db)):
    require_plan_access(db,pid,tid,key)
    return [plan_dict(db,p) for p in db.query(ExercisePlan).filter_by(patient_id=pid,therapist_id=tid).order_by(ExercisePlan.created_at.desc())]
@router.post('/therapists/{tid}/patients/{pid}/plans')
def add_plan(tid:str,pid:str,data:PlanInput,key=Depends(bearer),db:Session=Depends(get_db)):
    require_plan_access(db,pid,tid,key)
    p=ExercisePlan(id=str(uuid4()),patient_id=pid,therapist_id=tid,**data.model_dump());db.add(p);db.commit();return plan_dict(db,p)
@router.post('/therapists/{tid}/patients/{pid}/plans/{plan_id}/close')
def close_plan(tid:str,pid:str,plan_id:UUID,key=Depends(bearer),db:Session=Depends(get_db)):
    require_plan_access(db,pid,tid,key);p=db.get(ExercisePlan,str(plan_id))
    if not p or p.patient_id!=pid or p.therapist_id!=tid:raise HTTPException(404,'الخطة غير موجودة.')
    p.active=False;db.commit();return plan_dict(db,p)
@router.post('/patients/{pid}/live-sessions')
def save_live(pid:str,data:LiveInput,key=Depends(bearer),db:Session=Depends(get_db)):
    authorized(db,pid,key)
    rid=str(data.receipt_id);old=db.get(LiveReceipt,rid)
    if old:
        if old.patient_id!=pid:raise HTTPException(409,'معرّف جلسة مستخدم.')
        return public_result(db.get(ExerciseSession,old.session_id))|{'duplicate':True}
    if data.repetitions>data.target or data.coverage<=0 or (data.pace and data.pace*data.repetitions>data.elapsed+1):raise HTTPException(422,'مؤشرات غير متسقة.')
    p=None
    if data.plan_id:
        p=db.get(ExercisePlan,str(data.plan_id))
        if not p or p.patient_id!=pid or not p.active or not permitted(db,pid,p.therapist_id):raise HTTPException(403,'الخطة غير متاحة.')
        if (p.exercise_id,p.side,p.target)!=(data.exercise_id,data.side,data.target):raise HTTPException(422,'الجلسة لا تطابق الخطة.')
    record=ExerciseSession(patient_id=pid,exercise_id=data.exercise_id,side=data.side,repetitions=data.repetitions,range_of_motion=data.rom,avg_rep_seconds=data.pace,coverage=data.coverage,data_quality='client_reported',analysis_version='live-v351-'+data.sensitivity,feedback='مؤشرات مباشرة مرسلة من جهاز المريض، غير متحققة من الخادم ولا تمثل تشخيصًا.')
    try:
        db.add(record);db.flush();db.add(LiveReceipt(id=rid,patient_id=pid,session_id=record.id,plan_id=p.id if p else None,completed=bool(p and data.repetitions>=p.target)));db.commit()
    except IntegrityError:
        db.rollback();old=db.get(LiveReceipt,rid)
        if old and old.patient_id==pid:return public_result(db.get(ExerciseSession,old.session_id))|{'duplicate':True}
        raise HTTPException(409,'تعذر حفظ الجلسة.')
    return public_result(record)|{'duplicate':False}
