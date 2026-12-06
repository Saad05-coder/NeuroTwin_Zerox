"""Isolated private-LAN live viewer. No patient database, uploads or reports."""
from pathlib import Path
from ipaddress import IPv4Address, IPv4Network
import re
from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, RedirectResponse, PlainTextResponse
from .live import router

ROOT = Path(__file__).resolve().parent
NETWORKS = [IPv4Network(n) for n in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16')]

def private_ip(ip):
    value = IPv4Address(ip)
    if not any(value in net for net in NETWORKS):
        raise ValueError('Use your laptop private Wi-Fi IPv4 address (RFC1918).')
    return str(value)

def create_app(ip, token, port=8443):
    ip = private_ip(ip)
    if not re.fullmatch(r'[A-Za-z0-9_-]{24,64}', token):
        raise ValueError('Invalid pairing secret')
    if not isinstance(port,int) or not 1024 <= port <= 65535:
        raise ValueError('Invalid port')
    host = f'{ip}:{port}'
    app = FastAPI(title='NeuroTwin private mobile preview', docs_url=None, redoc_url=None, openapi_url=None)
    app.state.mobile_live_config = {'host':host,'origin':f'https://{host}','token':token}
    @app.middleware('http')
    async def security(request: Request, call_next):
        if request.url.scheme != 'https' or request.headers.get('host') != host:
            return PlainTextResponse('HTTPS and the configured private address are required.',400)
        response = await call_next(request)
        response.headers['Cache-Control'] = 'no-store'
        response.headers['Permissions-Policy'] = 'camera=(self), microphone=()'
        response.headers['X-Content-Type-Options'] = 'nosniff'
        response.headers['X-Frame-Options'] = 'DENY'
        response.headers['Referrer-Policy'] = 'no-referrer'
        response.headers['Content-Security-Policy'] = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' blob:; connect-src 'self' wss://"+host+"; frame-ancestors 'none'; object-src 'none'; base-uri 'none'"
        return response
    @app.get('/')
    def root():
        return RedirectResponse('/twin/')
    @app.get('/twin/')
    def viewer():
        return FileResponse(ROOT/'twin_viewer.html', media_type='text/html')
    @app.get('/twin/subject.glb')
    def model():
        return FileResponse(ROOT/'subject.glb', media_type='model/gltf-binary')
    app.include_router(router)
    return app
