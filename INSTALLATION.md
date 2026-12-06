# Installation and reproducibility

Reference environment: Ubuntu 24.04, Python 3.12, Node 18.19.1 (Node 20+ recommended for viewer tooling), modern Chromium browser. Other platforms are not verified. Run the README quick start first. If Python dependencies fail, use a fresh Python 3.12 virtual environment; do not upgrade NumPy to 2.x. Keep port 8080 free.

## Rebuild 3D assets if needed
From repository root:
```bash
cd tools/twin-v32
npm install
node --test *.test.mjs
npm run install-viewer
cd ../..
python3 apply_studio_theme.py
```
If the asset download fails, download `suited.glb` from https://github.com/kunalkushwaha/vsim/tree/main/packages/assets/library and use `npm run install-viewer -- --model=/absolute/path/suited.glb` instead. Reference model SHA-256: `1ca02308c5062b7545f2ed0fd932fcd416e49816ff37a86ce6d4880467cd082f`. Upstream main is mutable; verify the hash for the tested asset. Installer validates rig and textures. Keep backups private. Do not rerun incremental patch scripts on an already integrated release.

## Optional Flutter fallback
With Flutter installed and dependencies cached or downloaded:
```bash
cd mobile
flutter pub get
flutter build web --release --no-pub --base-href /patient/ --no-web-resources-cdn --dart-define=NEUROTWIN_API_URL=http://127.0.0.1:8080
cd ..
```
The fallback is served at `/patient/`; the primary workspace is `/`.

## Optional phone preview
See README_PHASE4C.md for certificate trust and pairing. From backend with venv active run `python mobile_preview.py --ip YOUR_LAPTOP_PRIVATE_IPV4` (replace placeholder). Both devices must be on a trusted local network. Transfer only the generated public CA certificate; never bypass TLS warnings. Remove temporary CA trust after testing. The isolated preview does not expose patient records or save sessions.

## Troubleshooting
- Address already in use: identify the old process with `lsof -iTCP:8080 -sTCP:LISTEN` and stop your old server.
- Camera: grant browser permission; use localhost or properly trusted HTTPS.
- Blank avatar: verify the model and bundled viewer exist; check WebGL support.
- Empty reports: create a consented session and grant therapist access.
- Offline: finish all dependency and asset downloads first, then disconnect internet and test localhost.
