"""Issue a first access key to a legacy profile from the database owner’s terminal."""

import argparse
from hashlib import sha256
from secrets import token_urlsafe

from app.database import Patient, PatientAccess, SessionLocal, init_db


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('patient_id')
    args = parser.parse_args()
    init_db()
    with SessionLocal() as db:
        patient = db.get(Patient, args.patient_id)
        if not patient or not patient.consent:
            parser.error('The consenting legacy profile was not found.')
        if db.get(PatientAccess, args.patient_id):
            parser.error('This profile already has an access key.')
        key = token_urlsafe(32)
        db.add(PatientAccess(patient_id=args.patient_id, key_hash=sha256(key.encode()).hexdigest()))
        db.commit()
        print(key)


if __name__ == '__main__':
    main()
