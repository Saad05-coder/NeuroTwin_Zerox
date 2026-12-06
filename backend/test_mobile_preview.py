from unittest import TestCase
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect
from app import live
from app.mobile_preview import create_app, private_ip
from mobile_preview import issue_certificate

IP='192.168.1.20'; HOST=IP+':8443'; ORIGIN='https://'+HOST; TOKEN='X'*32
class FakePose:
    def process(self,data): return {'11':[.1,.2,.3]}
    def close(self): pass
class MobileTests(TestCase):
    def setUp(self): self.client=TestClient(create_app(IP,TOKEN),base_url=ORIGIN)
    def connect(self,origin=ORIGIN,scheme='wss'):
        return self.client.websocket_connect(f'{scheme}://{HOST}/live/pose',headers={'origin':origin})
    def test_private_network_only(self):
        self.assertEqual(private_ip(IP),IP)
        for ip in ['8.8.8.8','127.0.0.1','169.254.1.2','0.0.0.0']:
            with self.assertRaises(ValueError): private_ip(ip)
    def test_no_patient_endpoints_and_no_http(self):
        for path in ['/patients','/analyze','/docs','/openapi.json','/patients/example/sessions']:
            self.assertEqual(self.client.get(path).status_code,404)
        self.assertEqual(self.client.get('http://'+HOST+'/').status_code,400)
        self.assertEqual(self.client.get(ORIGIN+'/',headers={'host':'bad.test'}).status_code,400)
        response=self.client.get('/',follow_redirects=False)
        self.assertEqual(response.status_code,307)
        self.assertEqual(response.headers['cache-control'],'no-store')
    def test_untrusted_origin_and_plain_ws(self):
        for origin,scheme in [('https://bad.test','wss'),(ORIGIN,'ws')]:
            with self.assertRaises(WebSocketDisconnect):
                with self.connect(origin,scheme): pass
    def test_wrong_key_or_missing_consent_rejected_before_model(self):
        for data in [{'type':'start','consent':True},{'type':'start','consent':True,'token':'Y'*32},{'type':'start','consent':False,'token':TOKEN}]:
            with patch.object(live,'LivePose') as pose:
                with self.connect() as ws:
                    ws.send_json(data)
                    with self.assertRaises(WebSocketDisconnect): ws.receive_json()
                pose.assert_not_called()
    def test_authorized_pose(self):
        with patch.object(live,'LivePose',return_value=FakePose()):
            with self.connect() as ws:
                ws.send_json({'type':'start','consent':True,'token':TOKEN})
                self.assertEqual(ws.receive_json(),{'type':'ready'})
                ws.send_bytes(b'frame')
                self.assertEqual(ws.receive_json(),{'type':'pose','points':{'11':[.1,.2,.3]}})
    def test_temporary_certificate_has_ip_and_no_ca_private_key(self):
        with TemporaryDirectory() as folder:
            cert,key,ca=issue_certificate(folder,IP)
            self.assertTrue(cert.is_file() and key.is_file() and ca.is_file())
            self.assertFalse((Path(folder)/'ca.key').exists())
