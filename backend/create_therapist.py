"""Provision a local demo therapist account from the database owner's terminal."""
import argparse
import re
from secrets import token_urlsafe
from app.main import digest
from app.database import init_db, SessionLocal
from app.therapist import Therapist

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('id')
    parser.add_argument('name')
    args=parser.parse_args()
    if not re.fullmatch(r'[A-Za-z0-9_-]{3,64}',args.id) or not 1<=len(args.name.strip())<=120:
        parser.error('Invalid ID or name')
    init_db()
    with SessionLocal() as db:
        if db.get(Therapist,args.id):
            parser.error('Therapist already exists; no key was changed.')
        key=token_urlsafe(32)
        db.add(Therapist(id=args.id,name=args.name.strip(),key_hash=digest(key)))
        db.commit()
        print('Therapist ID:',args.id)
        print('Private access key (save securely; not printed again):',key)
if __name__=='__main__': main()
