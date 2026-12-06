"""Run separately from other backend tests; uses a disposable database."""
import os,sys,unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from secrets import token_urlsafe
from unittest.mock import patch
from fastapi.testclient import TestClient
if 'app.database' in sys.modules:raise RuntimeError('Run test_workspace separately.')
_tmp=TemporaryDirectory(prefix='nt-workspace-')
with patch.dict(os.environ,{'DATABASE_URL':f'sqlite:///{Path(_tmp.name)/"workspace.db"}'}):
    from app.main import app,digest
    from app.database import SessionLocal
    from app.therapist import Therapist
    from app.portal import router
if not any(getattr(r,'path','')=='/workspace/profile/{pid}' for r in app.routes):app.include_router(router)
class WorkspaceTests(unittest.TestCase):
    def setUp(self):
        self.c=TestClient(app);self.c.__enter__();self.addCleanup(self.c.__exit__,None,None,None)
        self.pid='p-'+token_urlsafe(12);self.tid='t-'+token_urlsafe(12);self.tk=token_urlsafe(32)
        self.pk=self.c.post('/patients',json={'patient_id':self.pid,'display_name':'مريض الاختبار','consent':True}).json()['access_key']
        with SessionLocal() as db:db.add(Therapist(id=self.tid,name='Test',key_hash=digest(self.tk)));db.commit()
        self.path='/workspace/profile/'+self.pid
    def h(self,key):return {'Authorization':'Bearer '+key}
    def test_profile_requires_key(self):
        self.assertEqual(self.c.get(self.path).status_code,403)
        self.assertEqual(self.c.get(self.path,headers=self.h(self.tk)).status_code,403)
    def test_profile_is_private(self):
        r=self.c.get(self.path,headers=self.h(self.pk));self.assertEqual(r.status_code,200)
        self.assertEqual(r.json(),{'id':self.pid,'name':'مريض الاختبار'})
        self.assertEqual(r.headers['cache-control'],'no-store')
    def test_role_entry_assets(self):
        r=self.c.get('/');self.assertEqual(r.status_code,200)
        csp=r.headers['content-security-policy'];self.assertIn("frame-ancestors 'none'",csp);self.assertIn("frame-src 'self'",csp);self.assertIn("connect-src 'self'",csp);self.assertNotIn("'unsafe-inline'",csp)
        js=self.c.get('/portal.js');self.assertIn('#patient/login',js.text);self.assertIn('#therapist/login',js.text)
