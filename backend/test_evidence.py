"""Run alone; temporary database and mocked video inference, never real patient data."""
import os,sys,unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from secrets import token_urlsafe
from unittest.mock import patch
from fastapi.testclient import TestClient
if 'app.database' in sys.modules:raise RuntimeError('Run separately.')
_tmp=TemporaryDirectory()
with patch.dict(os.environ,{'DATABASE_URL':f'sqlite:///{Path(_tmp.name)/"test.db"}'}):
    from app.main import app,digest
    from app.database import SessionLocal
    from app.therapist import Therapist
    from app.evidence import extract_evidence,VideoEvidence

class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.c=TestClient(app);self.c.__enter__();self.addCleanup(self.c.__exit__,None,None,None)
        self.pid='p-'+token_urlsafe(10);self.tid='t-'+token_urlsafe(10);self.tk=token_urlsafe(32)
        self.pk=self.c.post('/patients',json={'patient_id':self.pid,'consent':True}).json()['access_key']
        with SessionLocal() as db:db.add(Therapist(id=self.tid,name='Test',key_hash=digest(self.tk)));db.commit()
        self.p='/patients/'+self.pid;self.t='/therapists/'+self.tid+'/patients/'+self.pid
    def h(self,k):return {'Authorization':'Bearer '+k}
    def upload(self,save=None):
        m={'repetitions':2,'range_of_motion':50.,'avg_rep_seconds':2.,'coverage':.9,'data_quality':'good','feedback':'test','side':'left'}
        result={**m,'angle_series':[[0,20],[.1,None],[.2,80]],'bilateral':{'left':m},'motion':{'frames':['PRIVATE LANDMARKS']}}
        data={'patient_id':self.pid,'exercise_id':'arm_raise','consent':'true'}
        if save is not None:data['save_evidence']=str(save).lower()
        with patch('app.main.analyze_video',return_value=result):
            r=self.c.post('/analyze',data=data,files={'video':('test.mp4',b'a'*2048,'video/mp4')},headers=self.h(self.pk))
        self.assertEqual(r.status_code,200,r.text);return r.json()['session_id']
    def grant(self,allow):
        r=self.c.post(self.p+'/therapist-access',json={'therapist_id':self.tid,'allow':allow},headers=self.h(self.pk));self.assertEqual(r.status_code,200,r.text)
    def path(self,base,sid):return f'{base}/sessions/{sid}/evidence'
    def test_explicit_opt_in_and_no_landmarks(self):
        sid=self.upload(True);r=self.c.get(self.path(self.p,sid),headers=self.h(self.pk));self.assertEqual(r.status_code,200);d=r.json()['evidence'];self.assertEqual(d['angle_series'],[[0,20],[.1,None],[.2,80]]);self.assertEqual(d['bilateral']['left']['repetitions'],2)
        self.assertNotIn('PRIVATE LANDMARKS',r.text)
        with SessionLocal() as db:self.assertNotIn('PRIVATE LANDMARKS',db.get(VideoEvidence,sid).payload)
    def test_legacy_and_opt_out(self):
        for save in (None,False):
            sid=self.upload(save);self.assertIsNone(self.c.get(self.path(self.p,sid),headers=self.h(self.pk)).json()['evidence'])
    def test_grant_and_revoke(self):
        sid=self.upload(True);path=self.path(self.t,sid);self.assertEqual(self.c.get(path,headers=self.h(self.tk)).status_code,403);self.grant(True);self.assertEqual(self.c.get(path,headers=self.h(self.tk)).status_code,200);self.grant(False);self.assertEqual(self.c.get(path,headers=self.h(self.tk)).status_code,403)
    def test_wrong_role_and_no_key(self):
        sid=self.upload(True);path=self.path(self.p,sid);self.assertEqual(self.c.get(path).status_code,403);self.assertEqual(self.c.get(path,headers=self.h(self.tk)).status_code,403)
    def test_wrong_session(self):
        sid=self.upload(True);other='p-'+token_urlsafe(10);key=self.c.post('/patients',json={'patient_id':other,'consent':True}).json()['access_key'];self.assertEqual(self.c.get(self.path('/patients/'+other,sid),headers=self.h(key)).status_code,404)
    def test_invalid_trace(self):
        self.assertIsNone(extract_evidence({'angle_series':[[1,2],[1,3]]}));self.assertIsNone(extract_evidence({'angle_series':[[0,1],[float('nan'),2]]}));d=extract_evidence({'angle_series':[[0,181],[1,float('inf')]]});self.assertEqual(d['angle_series'],[[0,None],[1,None]])
