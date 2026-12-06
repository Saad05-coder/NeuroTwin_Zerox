import os
from datetime import datetime, timezone
from sqlalchemy import inspect, text, create_engine, Column, Integer, String, Boolean, Float, DateTime, Text, ForeignKey
from sqlalchemy.orm import declarative_base, sessionmaker

DATABASE_URL = os.getenv("DATABASE_URL", "sqlite:///./data/neurotwin.db")

if DATABASE_URL.startswith("sqlite:///./"):
    db_rel_path = DATABASE_URL.replace("sqlite:///./", "", 1)
    db_dir = os.path.dirname(db_rel_path)
    if db_dir:
        os.makedirs(db_dir, exist_ok=True)

connect_args = {"check_same_thread": False} if DATABASE_URL.startswith("sqlite") else {}
engine = create_engine(DATABASE_URL, connect_args=connect_args, future=True)
SessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False, future=True)
Base = declarative_base()


class Patient(Base):
    __tablename__ = "patients"
    id = Column(String(64), primary_key=True, index=True)
    display_name = Column(String(120), nullable=True)
    consent = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime, default=lambda: datetime.now(timezone.utc))


class PatientAccess(Base):
    __tablename__ = "patient_access"
    patient_id = Column(String(64), ForeignKey("patients.id"), primary_key=True)
    key_hash = Column(String(64), nullable=False)


class ExerciseSession(Base):
    __tablename__ = "sessions"
    id = Column(Integer, primary_key=True, index=True)
    patient_id = Column(String(64), ForeignKey("patients.id"), nullable=False, index=True)
    exercise_id = Column(String(64), nullable=False)
    repetitions = Column(Integer, nullable=False, default=0)
    range_of_motion = Column(Float, nullable=True)
    avg_rep_seconds = Column(Float, nullable=True)
    data_quality = Column(String(30), nullable=False)
    feedback = Column(Text, nullable=False)
    side = Column(String(10), nullable=True)
    coverage = Column(Float, nullable=True)
    analysis_version = Column(String(32), nullable=True)
    created_at = Column(DateTime, default=lambda: datetime.now(timezone.utc))


def init_db():
    Base.metadata.create_all(bind=engine)
    # Additive migration for existing prototype databases; run one worker during migration.
    with engine.begin() as conn:
        columns = {c["name"] for c in inspect(conn).get_columns("sessions")}
        for name, kind in [("side", "VARCHAR(10)"), ("coverage", "FLOAT"), ("analysis_version", "VARCHAR(32)")]:
            if name not in columns:
                conn.execute(text(f"ALTER TABLE sessions ADD COLUMN {name} {kind}"))


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
