"""Local-only live pose preview. Frames are processed in memory and not recorded."""
import asyncio
from concurrent.futures import ThreadPoolExecutor
import math
from secrets import compare_digest
import time
from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from .analyzer import POSE_POINTS

router = APIRouter()
MAX_FRAME_BYTES = 200_000
LOCAL_ORIGINS = {'http://127.0.0.1:8080', 'http://localhost:8080'}
active = False

class LivePose:
    def __init__(self):
        import cv2
        import numpy as np
        import mediapipe as mp
        self.cv2, self.np = cv2, np
        self.model = mp.solutions.pose.Pose(model_complexity=0,
            min_detection_confidence=.5, min_tracking_confidence=.5)

    def process(self, data):
        if len(data) > MAX_FRAME_BYTES or not data.startswith(b'\xff\xd8'):
            raise ValueError('invalid JPEG')
        frame = self.cv2.imdecode(self.np.frombuffer(data, dtype=self.np.uint8), self.cv2.IMREAD_COLOR)
        if frame is None or max(frame.shape[:2]) > 640:
            raise ValueError('invalid dimensions')
        result = self.model.process(self.cv2.cvtColor(frame, self.cv2.COLOR_BGR2RGB))
        points = {}
        if result.pose_landmarks and result.pose_world_landmarks:
            for k in POSE_POINTS:
                p = result.pose_world_landmarks.landmark[k]
                q = result.pose_landmarks.landmark[k]
                if q.visibility >= .6 and 0 <= q.x <= 1 and 0 <= q.y <= 1 and all(math.isfinite(x) and abs(x) < 10 for x in (p.x,p.y,p.z)):
                    points[str(k)] = [round(p.x,5),round(p.y,5),round(p.z,5)]
        return points

    def close(self):
        self.model.close()

@router.websocket('/live/pose')
async def live_pose(ws: WebSocket):
    global active
    # The desktop app remains loopback-only. A separate TLS-only demo app can
    # explicitly configure one private origin and an ephemeral pairing secret.
    mobile = getattr(ws.app.state, 'mobile_live_config', None)
    if mobile is None:
        trusted = ws.headers.get('origin') in LOCAL_ORIGINS and ws.url.hostname in {'localhost','127.0.0.1'}
    else:
        trusted = (ws.scope.get('scheme') == 'wss' and ws.headers.get('origin') == mobile['origin']
                   and ws.headers.get('host') == mobile['host'])
    if not trusted or active:
        await ws.close(code=1008)
        return
    active = True
    executor = ThreadPoolExecutor(max_workers=1)
    loop = asyncio.get_running_loop()
    model = None
    try:
        await ws.accept()
        consent = await asyncio.wait_for(ws.receive_json(), timeout=10)
        if mobile is None:
            authorized = consent == {'type':'start','consent':True}
        else:
            key = consent.get('token') if isinstance(consent, dict) else None
            authorized = (isinstance(consent, dict) and set(consent) == {'type','consent','token'}
                          and consent.get('type') == 'start' and consent.get('consent') is True
                          and isinstance(key,str) and key.isascii() and 24 <= len(key) <= 64
                          and compare_digest(key, mobile['token']))
        if not authorized:
            await ws.close(code=1008)
            return
        model = await loop.run_in_executor(executor, LivePose)
        await ws.send_json({'type':'ready'})
        started = time.monotonic()
        last = 0.
        while time.monotonic() - started < 300:
            data = await asyncio.wait_for(ws.receive_bytes(), timeout=15)
            if len(data) > MAX_FRAME_BYTES:
                await ws.close(code=1009)
                return
            if time.monotonic() - last < .06:
                await asyncio.sleep(.06 - (time.monotonic() - last))
            last = time.monotonic()
            try:
                points = await loop.run_in_executor(executor, model.process, data)
            except ValueError:
                await ws.send_json({'type':'pose','points':{},'invalid':True})
                continue
            await ws.send_json({'type':'pose','points':points})
        await ws.close(code=1000)
    except (WebSocketDisconnect, asyncio.TimeoutError):
        try: await ws.close(code=1000)
        except (RuntimeError, WebSocketDisconnect): pass
    except Exception:
        try:
            await ws.send_json({'type':'error'})
            await ws.close(code=1011)
        except (RuntimeError, WebSocketDisconnect): pass
    finally:
        try:
            if model is not None:
                await loop.run_in_executor(executor, model.close)
        finally:
            executor.shutdown(wait=False)
            active = False
