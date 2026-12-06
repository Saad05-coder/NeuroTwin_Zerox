# Privacy and security scope

The prototype runs locally by default, with patient and therapist access keys and explicit sharing permissions. Keys are sensitive; never include them in screenshots, documentation, logs or Git. Patient authorization is enforced server-side. Uploaded video is processed temporarily and removed by design; consented session summaries and optional angle traces remain in SQLite. Live summaries are client-reported. The isolated phone preview uses temporary TLS and pairing, not production identity management.

Do not publish database files, backups, recordings, credentials or certificates. Use disposable demonstration accounts. Local storage is not claimed to be encrypted at rest. Production deployment requires additional security review, retention/deletion policy, clinical validation and applicable regulatory assessment. Do not expose this development server to the public internet.
