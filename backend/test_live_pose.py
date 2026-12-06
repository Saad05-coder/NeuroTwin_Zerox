"""Local protocol tests: inference mocked, never uses a real camera."""
from unittest import TestCase
from unittest.mock import patch
from fastapi import FastAPI
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect
from app import live

class FakePose:
    closed = False
    def process(self,data):
        if data == b'bad': raise ValueError()
        return {'11':[.1,.2,.3]}
    def close(self): self.closed=True

class LiveTests(TestCase):
    def setUp(self):
        app=FastAPI();app.include_router(live.router)
        self.client=TestClient(app,base_url='http://127.0.0.1:8080')
    def test_consent_required(self):
        with self.client.websocket_connect('ws://127.0.0.1:8080/live/pose',headers={'origin':'http://127.0.0.1:8080'}) as ws:
            ws.send_json({'type':'start','consent':False})
            with self.assertRaises(WebSocketDisconnect): ws.receive_json()
    def test_rejects_untrusted_origin(self):
        with self.assertRaises(WebSocketDisconnect):
            with self.client.websocket_connect('ws://127.0.0.1:8080/live/pose',headers={'origin':'https://example.com'}): pass
    def test_frame_response_and_invalid_frame(self):
        model=FakePose()
        with patch.object(live,'LivePose',return_value=model):
            with self.client.websocket_connect('ws://127.0.0.1:8080/live/pose',headers={'origin':'http://127.0.0.1:8080'}) as ws:
                ws.send_json({'type':'start','consent':True});self.assertEqual(ws.receive_json(),{'type':'ready'})
                ws.send_bytes(b'frame');self.assertEqual(ws.receive_json(),{'type':'pose','points':{'11':[.1,.2,.3]}})
                ws.send_bytes(b'bad');self.assertEqual(ws.receive_json(),{'type':'pose','points':{},'invalid':True})
        self.assertTrue(model.closed)
    def test_frame_size_limit(self):
        with patch.object(live,'LivePose',return_value=FakePose()):
            with self.client.websocket_connect('ws://127.0.0.1:8080/live/pose',headers={'origin':'http://127.0.0.1:8080'}) as ws:
                ws.send_json({'type':'start','consent':True});ws.receive_json()
                ws.send_bytes(b'x'*(live.MAX_FRAME_BYTES+1))
                with self.assertRaises(WebSocketDisconnect) as err:ws.receive_json()
                self.assertEqual(err.exception.code,1009)
