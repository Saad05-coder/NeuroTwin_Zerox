"""Run alone; all writes isolated in a temporary test database."""
import os,sys
from tempfile import TemporaryDirectory
from pathlib import Path
from unittest import TestCase
from unittest.mock import patch
from uuid import uuid4
from secrets import token_urlsafe
from fastapi.testclient import TestClient
if 'app.database' in sys.modules:raise RuntimeError('Run test_care separately.')
_tmp=TemporaryDirectory(prefix='nt-care-tests-')
with patch.dict(os.environ,{'DATABASE_URL':f'sqlite:///{Path(_tmp.name)/"care.db"}'}):
    from app.main import app,digest
    from app.database import SessionLocal,Patient
    from app.therapist import Therapist
    from app.care import router
if not any(getattr(r,'path','')=='/care/' for r in app.routes):app.include_router(router)
class CareTests(TestCase):
    def setUp(self):
        self.c=TestClient(app);self.c.__enter__();self.addCleanup(self.c.__exit__,None,None,None)
        self.pid='p-'+uuid4().hex;self.tid='t-'+uuid4().hex;self.tk=token_urlsafe(32)
        self.pk=self.c.post('/patients',json={'patient_id':self.pid,'consent':True}).json()['access_key']
        with SessionLocal() as db:db.add(Therapist(id=self.tid,name='Test',key_hash=digest(self.tk)));db.commit()
        self.p='/patients/'+self.pid;self.t='/therapists/'+self.tid+'/patients/'+self.pid
        self.payload={'receipt_id':str(uuid4()),'exercise_id':'arm_raise','side':'left','repetitions':3,'target':3,'rom':55,'pace':2,'coverage':.9,'elapsed':9,'sensitivity':'40','consent':True}
    def h(self,k):return {'Authorization':'Bearer '+k}
    def post(self,path,body,key=None):return self.c.post(path,json=body,headers=self.h(key or self.pk))
    def grant(self,allow=True):return self.post(self.p+'/therapist-access',{'therapist_id':self.tid,'allow':allow})
    def allow(self,allow=True):return self.post(self.p+'/care-permission',{'therapist_id':self.tid,'allow':allow})
    def plan(self):return self.post(self.t+'/plans',{'exercise_id':'arm_raise','side':'left','target':3,'sessions':2},self.tk)
    def setup_plan(self):self.grant();self.allow();r=self.plan();self.assertEqual(r.status_code,200,r.text);return r.json()['id']
    def test_assets(self):
        for p in ['/care/','/care/ui.js','/care/ui.css']:self.assertEqual(self.c.get(p).status_code,200)
    def test_grant_not_plan_permission(self):
        self.assertEqual(self.allow().status_code,403);self.grant();self.assertEqual(self.plan().status_code,403);self.assertEqual(self.allow().status_code,200);self.assertEqual(self.plan().status_code,200)
    def test_role_separation(self):
        self.grant();self.assertEqual(self.post(self.p+'/care-permission',{'therapist_id':self.tid,'allow':True},self.tk).status_code,403);self.assertEqual(self.post(self.p+'/live-sessions',self.payload,self.tk).status_code,403)
    def test_save_and_idempotency(self):
        pid=self.setup_plan();self.payload['plan_id']=pid
        a=self.post(self.p+'/live-sessions',self.payload);b=self.post(self.p+'/live-sessions',self.payload);self.assertEqual(a.status_code,200,a.text);self.assertEqual(a.json()['session_id'],b.json()['session_id']);self.assertTrue(b.json()['duplicate']);self.assertEqual(a.json()['data_quality'],'client_reported');self.assertNotIn('points',a.json());d=self.c.get(self.t+'/plans',headers=self.h(self.tk)).json();self.assertEqual(d[0]['completed'],1);r=self.c.get(self.t+'/progress',headers=self.h(self.tk)).json();self.assertEqual(r['total_sessions'],1)
    def test_partial_does_not_complete_plan(self):
        self.payload.update(plan_id=self.setup_plan(),repetitions=1);self.assertEqual(self.post(self.p+'/live-sessions',self.payload).status_code,200);self.assertEqual(self.c.get(self.p+'/care',headers=self.h(self.pk)).json()['plans'][0]['completed'],0)
    def test_invalid_payload_and_mismatch(self):
        self.payload['plan_id']=self.setup_plan();self.assertEqual(self.post(self.p+'/live-sessions',dict(self.payload,side='right')).status_code,422);self.assertEqual(self.post(self.p+'/live-sessions',dict(self.payload,repetitions=99)).status_code,422);self.assertEqual(self.post(self.p+'/live-sessions',dict(self.payload,video='private')).status_code,422);self.assertEqual(self.post(self.p+'/live-sessions',dict(self.payload,consent=False)).status_code,422)
    def test_revocation_and_regrant(self):
        self.payload['plan_id']=self.setup_plan();self.grant(False);self.assertEqual(self.post(self.p+'/live-sessions',self.payload).status_code,403);self.grant();self.assertEqual(self.plan().status_code,403);self.allow();self.assertEqual(self.c.get(self.p+'/care',headers=self.h(self.pk)).json()['plans'],[])
    def test_permission_revocation(self):
        self.payload['plan_id']=self.setup_plan();self.allow(False);self.assertEqual(self.post(self.p+'/live-sessions',self.payload).status_code,403);self.assertEqual(self.c.get(self.t+'/plans',headers=self.h(self.tk)).status_code,403)
