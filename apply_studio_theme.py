"""Apply presentation-only CSS to the existing compiled viewer and template, with backups."""
from pathlib import Path
from datetime import datetime
from urllib.parse import quote
import shutil
ROOT=Path(__file__).resolve().parent
FILES=[ROOT/'backend/app/twin_viewer.html',ROOT/'tools/twin-v32/template.html']
START='<!-- NEUROTWIN_STUDIO_THEME_V39 -->'
END='<!-- END_NEUROTWIN_STUDIO_THEME_V39 -->'
CSS='''
:root{--studio-mint:#83e5cc;--studio-deep:#103d48;--studio-line:#335b64}html,body{background:#102f39;color:#f0faf7;font-family:system-ui,sans-serif}main{max-width:1350px;margin:auto;padding:18px;gap:12px;height:auto;min-height:100dvh}header{padding:6px 3px 10px;border-bottom:1px solid #335b64;gap:12px}h1{font-size:20px;font-weight:700;letter-spacing:-.3px}.sub,small{font-size:12px;color:#c0d8d6}.stage{flex:none;height:clamp(360px,54vh,620px);min-height:320px;border-radius:20px;border-color:#3c666c;background:radial-gradient(ellipse at 50% 40%,#295c61,#102f39 77%)}.hud{padding:11px;border-radius:12px;background:#103d48e8;border-color:#4a747a}.hud strong{color:#83e5cc;font-size:25px}.notice{background:#103d48e8;border-radius:11px;padding:10px;color:#e3f4ef}.row{gap:10px}button,select,input:not([type=checkbox]):not([type=range]){min-height:44px;border-radius:10px;padding:8px 12px;border:1px solid #4a7279;background:#1c4651;color:#eefaf7;font:inherit;font-size:13px;max-width:100%}button:not(:disabled){cursor:pointer}button[aria-pressed=true],#coachStart{background:#087d70;border-color:#83e5cc}button:focus-visible,select:focus-visible,input:focus-visible,a:focus-visible{outline:3px solid #83e5cc;outline-offset:3px}#coachPanel{background:#153e48;border-radius:17px;border-color:#3c666c;padding:15px;gap:12px}#coachPanel h2{font-size:18px}#coachPanel .metric{padding:10px;border-radius:10px;background:#102f39;border-color:#335b64}#coachPanel .metric strong{color:#83e5cc;font-size:20px}#coachPanel .metrics{grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:8px}#careSave{padding:14px;background:#10333d;border:1px solid #3c666c;border-radius:12px;display:grid;gap:10px}#careSave form{display:flex;flex-wrap:wrap;align-items:center;gap:10px}#careSave label{display:flex;align-items:center;gap:8px;flex-wrap:wrap}#careSave input:not([type=checkbox]){max-width:210px}#careSave a{color:#83e5cc}#careSave[hidden]{display:none}footer{font-size:12px;line-height:1.6;color:#c0d8d6}#coachVoice,#coachVoiceStatus,label:has(#coachVoice){display:none}#livePreview{border-radius:12px}input[type=checkbox]{accent-color:#83e5cc}a{color:#83e5cc}@media(max-width:600px){main{padding:10px;gap:10px}.stage{height:clamp(280px,46dvh,440px);min-height:280px}h1{font-size:17px}.hud strong{font-size:19px}#coachPanel{padding:12px}#coachPanel .metrics{grid-template-columns:repeat(2,minmax(0,1fr))}.row label{min-height:44px}#careSave form{display:grid}#careSave input:not([type=checkbox]){max-width:100%}}@media(prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
'''
# Embedded favicon works on the isolated mobile preview as well (no extra route).
ICON=(ROOT/'backend/app/neurotwin.svg').read_text()
BLOCK=START+'\n<link rel="icon" href="data:image/svg+xml,'+quote(ICON,safe='')+'">\n<style>'+CSS+'</style>\n'+END+'\n'
def decorate(s):
    if START in s:
        a=s.index(START);b=s.index(END,a)+len(END)
        s=s[:a]+s[b:].lstrip('\n')
    if '</head>' not in s or 'id="view"' not in s or 'id="coachPanel"' not in s:
        raise ValueError('Unexpected viewer structure; refusing to edit.')
    # This is only a navigation label/link and does not touch any bundled JS.
    s=s.replace('href="/care/">العودة إلى مساحة الرعاية','href="/">العودة إلى NeuroTwin')
    return s.replace('</head>',BLOCK+'</head>',1)
def main():
    candidates=[(p,p.read_text(encoding='utf-8')) for p in FILES if p.is_file()]
    if len(candidates)!=2:raise SystemExit('Viewer or template not found; nothing changed.')
    edited=[(p,decorate(s)) for p,s in candidates]
    backup=ROOT/'tools/twin-v32/.backup'/('studio-'+datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    backup.mkdir(parents=True)
    for p,_ in candidates:shutil.copy2(p,backup/p.name)
    for p,s in edited:p.write_text(s,encoding='utf-8')
    print('Studio theme applied. Backups:',backup)
if __name__=='__main__':main()
