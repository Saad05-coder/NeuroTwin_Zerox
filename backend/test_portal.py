import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from fastapi import FastAPI
from fastapi.testclient import TestClient
from app import portal

class PortalTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)/'web'
        self.base.mkdir()
        p = patch.object(portal,'BUILD',self.base)
        p.start(); self.addCleanup(p.stop)
        app = FastAPI(); app.include_router(portal.router)
        self.client = TestClient(app)
    def test_home_links(self):
        r = self.client.get('/')
        self.assertEqual(r.status_code,200)
        self.assertIn('/portal.js',r.text)
        js = self.client.get('/portal.js').text
        for path in ['#patient/login','#therapist/login','/twin/']:
            self.assertIn(path,js)
        self.assertNotIn('href="/docs"',r.text)
        self.assertIn("frame-ancestors 'none'",r.headers['content-security-policy'])
    def test_css(self):
        self.assertEqual(self.client.get('/portal.css').status_code,200)
    def test_brand_assets(self):
        for path in ['/portal.js','/neurotwin.svg','/portal-art.svg','/portal-font/regular','/portal-font/bold']:
            self.assertEqual(self.client.get(path).status_code,200)
        self.assertEqual(self.client.get('/portal-font/other').status_code,404)
    def test_missing_build(self):
        self.assertEqual(self.client.get('/patient/').status_code,503)
        self.assertIn('127.0.0.1:8081',self.client.get('/patient/').text)
    def test_release_assets(self):
        (self.base/'index.html').write_text('patient release')
        (self.base/'main.dart.js').write_text('console.log(1)')
        (self.base/'engine.wasm').write_bytes(b'wasm')
        self.assertEqual(self.client.get('/patient/').text,'patient release')
        self.assertEqual(self.client.get('/patient/main.dart.js').status_code,200)
        self.assertEqual(self.client.get('/patient/engine.wasm').headers['content-type'],'application/wasm')
        self.assertEqual(self.client.get('/patient/missing.js').status_code,404)
    def test_no_escape(self):
        (self.base.parent/'secret').write_text('private')
        (self.base/'escape').symlink_to(self.base.parent/'secret')
        self.assertEqual(self.client.get('/patient/escape').status_code,404)
        self.assertEqual(self.client.get('/patient/%2e%2e/secret').status_code,404)
        self.assertEqual(self.client.get('/patient/.hidden').status_code,404)
    def test_redirect(self):
        self.assertEqual(self.client.get('/patient',follow_redirects=False).headers['location'],'/patient/')
