"""Optional derived video evidence. No frames, landmarks, video, or credentials stored."""
import json, math
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import Column, Integer, ForeignKey, Text
from .database import Base, get_db, ExerciseSession, Patient
from .main import authorized, bearer
from .therapist import therapist_auth, TherapistGrant

router=APIRouter()
class VideoEvidence(Base):
    __tablename__='video_evidence'
    session_id=Column(Integer,ForeignKey('sessions.id'),primary_key=True)
    payload=Column(Text,nullable=False)

def number(v,lo,hi):
    return v if type(v) in (int,float) and math.isfinite(v) and lo<=v<=hi else None

def extract_evidence(result):
    trace=result.get('angle_series')
    if not isinstance(trace,list) or not 2<=len(trace)<=2000:return None
    clean=[];prev=-1
    for row in trace:
        if not isinstance(row,(list,tuple)) or len(row)!=2:return None
        t=number(row[0],0,61)
        if t is None or t<=prev:return None
        prev=t;clean.append([t,number(row[1],0,180)])
    bilateral={}
    for side in ('left','right'):
        m=(result.get('bilateral') or {}).get(side)
        if not isinstance(m,dict):continue
        bilateral[side]={k:number(m.get(k),0,hi) for k,hi in [('repetitions',1000),('range_of_motion',180),('avg_rep_seconds',61),('coverage',1),('valid_frames',2000)]}
    return {'angle_series':clean,'bilateral':bilateral,'duration':round(clean[-1][0]-clean[0][0],3)}

def store_evidence(db,record,result):
    data=extract_evidence(result)
    if data is not None:db.add(VideoEvidence(session_id=record.id,payload=json.dumps(data,allow_nan=False,separators=(',',':'))))

def read_evidence(db,pid,sid):
    record=db.get(ExerciseSession,sid)
    if not record or record.patient_id!=pid:raise HTTPException(404,'الجلسة غير موجودة.')
    row=db.get(VideoEvidence,sid)
    return {'session_id':sid,'evidence':json.loads(row.payload) if row else None}

@router.get('/patients/{pid}/sessions/{sid}/evidence')
def patient_evidence(pid:str,sid:int,key=Depends(bearer),db=Depends(get_db)):
    authorized(db,pid,key)
    return read_evidence(db,pid,sid)

@router.get('/therapists/{tid}/patients/{pid}/sessions/{sid}/evidence')
def therapist_evidence(tid:str,pid:str,sid:int,key=Depends(bearer),db=Depends(get_db)):
    therapist_auth(tid,key,db)
    p=db.get(Patient,pid)
    if not p or not p.consent or not db.get(TherapistGrant,(pid,tid)):raise HTTPException(403,'لا توجد موافقة على مشاركة هذا الملف.')
    return read_evidence(db,pid,sid)
