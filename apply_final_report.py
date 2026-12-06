"""Add opt-in evidence capture to the existing upload handler; preserve other routes."""
from pathlib import Path
from datetime import datetime
import shutil, ast
root=Path(__file__).resolve().parent
p=root/'backend/app/main.py'
s=p.read_text(encoding='utf-8');original=s
signature='video:UploadFile=File(...),key=Depends(bearer),db:Session=Depends(get_db)):'
replacement='video:UploadFile=File(...),key=Depends(bearer),db:Session=Depends(get_db),save_evidence:bool=Form(False)):'
anchor='    comp=comparison(db,record)\n    db.commit()'
new='    comp=comparison(db,record)\n    if save_evidence:\n        from .evidence import store_evidence\n        store_evidence(db,record,result)\n    db.commit()'
registration='from .evidence import router as evidence_router\napp.include_router(evidence_router)'
if replacement not in s:
    if s.count(signature)!=1 or s.count(anchor)!=1:raise SystemExit('Unexpected main.py layout. No changes made.')
    s=s.replace(signature,replacement,1).replace(anchor,new,1)
if new not in s:raise SystemExit('Unexpected evidence hook. No changes made.')
if registration not in s:s=s.rstrip()+'\n\n'+registration+'\n'
ast.parse(s)
if original!=s:
    backup=root/'tools/twin-v32/.backup'/('report-'+datetime.now().strftime('%Y%m%d-%H%M%S-%f'));backup.mkdir(parents=True)
    shutil.copy2(p,backup/'main.py');p.write_text(s,encoding='utf-8');print('Evidence hook installed. Backup:',backup)
else:print('Evidence hook already installed.')
