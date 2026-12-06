# Testing

From `backend` with the venv active, install test requirements if present (`python -m pip install -r requirements-test.txt`; install httpx if missing). Run suites separately because some use isolated database configuration:
```bash
for suite in test_live_pose test_mobile_preview test_therapist test_care test_portal test_workspace test_evidence; do
  python -m unittest -v "$suite" || break
done
```
From `tools/twin-v32`: `node --test *.test.mjs`.

V4 patch development reported 55 JavaScript and 50 targeted Python tests passing on a reconstructed source tree, including mocked inference. These are not fresh-clone or clinical validation results. Run again on the actual release. The original `eval_suite` includes a known missing bundled demo clip test; do not represent it as passing unless resolved.

Manual acceptance: patient login, video upload, upright replay and layers, live adaptive counter, save summary, sharing and revocation, therapist plan assignment, detailed reports, print preview, offline runtime, phone preview. Clinical accuracy, device performance and production security are not validated.
