"""Local entry point and optional self-hosted Flutter web release. No changes to care APIs."""
from pathlib import Path
from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse, RedirectResponse, HTMLResponse

router = APIRouter()
ROOT = Path(__file__).resolve().parent
BUILD = ROOT.parent.parent / 'mobile' / 'build' / 'web'
HEADERS = {'Cache-Control':'no-store','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'}
PORTAL_HEADERS = {**HEADERS, 'Content-Security-Policy':"default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self'; frame-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"}

@router.get('/', include_in_schema=False)
def portal():
    return FileResponse(ROOT/'portal.html', media_type='text/html', headers=PORTAL_HEADERS)

@router.get('/portal.css', include_in_schema=False)
def portal_css():
    return FileResponse(ROOT/'portal.css', media_type='text/css', headers=HEADERS)

@router.get('/portal.js', include_in_schema=False)
def portal_js():
    return FileResponse(ROOT/'portal.js', media_type='application/javascript', headers=HEADERS)

@router.get('/neurotwin.svg', include_in_schema=False)
def portal_icon():
    return FileResponse(ROOT/'neurotwin.svg', media_type='image/svg+xml', headers=HEADERS)

@router.get('/portal-art.svg', include_in_schema=False)
def portal_art():
    return FileResponse(ROOT/'portal-art.svg', media_type='image/svg+xml', headers=HEADERS)

@router.get('/portal-font/{weight}', include_in_schema=False)
def portal_font(weight: str):
    if weight not in ('regular','bold'):
        raise HTTPException(404)
    return FileResponse(ROOT/('portal-font-'+weight+'.ttf'), media_type='font/ttf', headers=HEADERS)

from fastapi import Depends
from .database import get_db
from .main import authorized, bearer

@router.get('/workspace/profile/{pid}', include_in_schema=False)
def profile(pid: str, key=Depends(bearer), db=Depends(get_db)):
    patient = authorized(db,pid,key)
    return {'id':patient.id,'name':patient.display_name or patient.id}

@router.get('/patient', include_in_schema=False)
def patient_redirect():
    return RedirectResponse('/patient/')

@router.get('/patient/{asset:path}', include_in_schema=False)
def patient_assets(asset: str):
    base = BUILD.resolve()
    # Only serve files in the compiled web directory, never source or patient data.
    if any(part.startswith('.') for part in asset.split('/') if part):
        raise HTTPException(404)
    file = (base / (asset or 'index.html')).resolve()
    if not file.is_relative_to(base):
        raise HTTPException(404)
    if not file.is_file():
        if not asset and not (base/'index.html').is_file():
            return HTMLResponse('''<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>NeuroTwin | تحليل الفيديو</title><link rel="stylesheet" href="/portal.css"><main><a href="/">← NeuroTwin</a><section class="hero"><div><h1>تحليل الفيديو</h1><p>نسخة Flutter المجمعة غير متاحة بعد. استخدم نسخة التطوير المحلية بعد تشغيلها، أو أنشئ نسخة الإصدار باتباع README_PHASE6.md.</p><a class="button" href="http://127.0.0.1:8081/">فتح نسخة التطوير المحلية</a><a class="button secondary" href="/">العودة للرئيسية</a></div></section></main></html>''', status_code=503, headers=PORTAL_HEADERS)
        raise HTTPException(404)
    media = 'application/wasm' if file.suffix=='.wasm' else 'application/javascript' if file.suffix=='.js' else None
    return FileResponse(file, media_type=media, headers=HEADERS)
