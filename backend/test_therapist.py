"""Run standalone: python -m unittest -v test_therapist (isolated DB)."""
import os
import sys
from tempfile import TemporaryDirectory
from pathlib import Path
from unittest import TestCase
from uuid import uuid4
from unittest.mock import patch
from fastapi.testclient import TestClient
from secrets import token_urlsafe
if "app.database" in sys.modules:
    raise RuntimeError("Run test_therapist alone in a fresh Python process to isolate the database.")
_tmp=TemporaryDirectory(prefix='nt-therapist-tests-')
with patch.dict(os.environ,{'DATABASE_URL':f'sqlite:///{Path(_tmp.name)/"test.db"}'}):
    from app.main import app, digest
    from app.database import SessionLocal, Patient, ExerciseSession
    from app.therapist import Therapist, router
if not any(getattr(r,'path','')=='/therapist/' for r in app.routes):
    app.include_router(router)

class TherapistTests(TestCase):
    def setUp(self):
        self.client=TestClient(app);self.client.__enter__();self.addCleanup(self.client.__exit__,None,None,None)
        self.pid='p-'+uuid4().hex;self.tid='t-'+uuid4().hex;self.other='t-'+uuid4().hex
        self.pk=self.client.post('/patients',json={'patient_id':self.pid,'consent':True}).json()['access_key']
        self.tk=token_urlsafe(32);self.ok=token_urlsafe(32)
        with SessionLocal() as db:
            db.add_all([Therapist(id=self.tid,name='Test Therapist',key_hash=digest(self.tk)),Therapist(id=self.other,name='Other Therapist',key_hash=digest(self.ok))]);db.commit()
    def auth(self,k):return {'Authorization':'Bearer '+k}
    def grant(self,allow=True,key=None):return self.client.post(f'/patients/{self.pid}/therapist-access',headers=self.auth(key or self.pk),json={'therapist_id':self.tid,'allow':allow})
    def roster(self,k=None):return self.client.get(f'/therapists/{self.tid}/patients',headers=self.auth(k or self.tk))
    def progress(self,k=None):return self.client.get(f'/therapists/{self.tid}/patients/{self.pid}/progress',headers=self.auth(k or self.tk))
    def test_dashboard_assets(self):
        r=self.client.get('/therapist/');self.assertEqual(r.status_code,200);self.assertIn('no-store',r.headers['cache-control']);self.assertEqual(self.client.get('/therapist/ui.js').status_code,200)
    def test_default_denied(self):
        self.assertEqual(self.roster().json()['patients'],[]);self.assertEqual(self.progress().status_code,403)
    def test_role_separation(self):
        self.assertEqual(self.grant(key=self.tk).status_code,403);self.assertEqual(self.roster(self.pk).status_code,403);self.assertEqual(self.roster(self.ok).status_code,403)
    def test_grant_and_revoke(self):
        self.assertEqual(self.grant().status_code,200);self.assertEqual(self.grant().status_code,200);self.assertEqual(self.roster().json()['patients'][0]['id'],self.pid);self.assertEqual(self.progress().status_code,200);self.assertEqual(self.grant(False).status_code,200);self.assertEqual(self.progress().status_code,403);self.assertEqual(self.roster().json()['patients'],[])
    def test_other_therapist_cannot_read(self):
        self.grant();r=self.client.get(f'/therapists/{self.other}/patients/{self.pid}/progress',headers=self.auth(self.ok));self.assertEqual(r.status_code,403)
    def test_consent_checked_each_request(self):
        self.grant()
        with SessionLocal() as db:db.get(Patient,self.pid).consent=False;db.commit()
        self.assertEqual(self.progress().status_code,403);self.assertEqual(self.roster().json()['patients'],[])
    def test_real_metrics_and_no_keys(self):
        self.grant()
        with SessionLocal() as db:
            db.add(ExerciseSession(patient_id=self.pid,exercise_id='arm_raise',repetitions=4,range_of_motion=75,avg_rep_seconds=2,data_quality='good',feedback='test',side='left',analysis_version='v3-world-1'));db.commit()
        r=self.progress();self.assertEqual(r.status_code,200);self.assertEqual(r.json()['sessions'][0]['range_of_motion'],75);self.assertNotIn('key_hash',r.text);self.assertNotIn(self.pk,r.text);self.assertEqual(r.headers['cache-control'],'no-store')
    def test_therapist_cannot_access_patient_api(self):
        self.grant();self.assertEqual(self.client.get(f'/patients/{self.pid}/sessions',headers=self.auth(self.tk)).status_code,403)
