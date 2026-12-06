"""NeuroTwin regression checks. Run `python -m unittest -v eval_suite`."""

import io
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch
from uuid import uuid4

from fastapi.testclient import TestClient

_test_dir = TemporaryDirectory(prefix='neurotwin-eval-')
with patch.dict(os.environ, {'DATABASE_URL': f'sqlite:///{Path(_test_dir.name) / "test.db"}'}):
    from app.analyzer import Observation, POSE_POINTS, _angle, summarize
    from app.database import ExerciseSession, Patient, SessionLocal
    from app.main import MAX_UPLOAD_BYTES, app


POSE = {
    11: [0.2, 0.45, 0], 12: [-0.2, 0.45, 0], 13: [0.2, 0.2, 0],
    14: [-0.2, 0.2, 0], 15: [0.2, 0.01, 0], 16: [-0.2, 0.01, 0],
    23: [0.13, 0, 0], 24: [-0.13, 0, 0],
}
CYCLE = [8] * 6 + [25, 45, 65, 86, 96, 100, 105, 101, 88, 65, 42, 25] + [8] * 6


def observations(angles, side='left'):
    return [Observation(i / 15, {side: angle} if angle is not None else {}, POSE)
            for i, angle in enumerate(angles)]


class MotionChecks(TestCase):
    def test_right_angle(self):
        self.assertAlmostEqual(_angle((0, 5), (0, 0), (8, 0)), 90)
        self.assertIsNone(_angle((0, 0), (0, 0), (8, 0)))

    def test_complete_cycles_and_raw_angle_trace(self):
        data = summarize(observations(CYCLE * 2), 30)
        self.assertEqual(data['repetitions'], 2)
        self.assertEqual(data['data_quality'], 'good')
        self.assertEqual(data['side'], 'left')
        self.assertGreater(data['range_of_motion'], 80)
        self.assertEqual([v[1] for v in data['angle_series']], CYCLE * 2)
        self.assertEqual(tuple(data['motion']['points']), POSE_POINTS)
        self.assertEqual(data['motion']['source'], 'observed_video')

    def test_short_clip_refused(self):
        with self.assertRaisesRegex(ValueError, 'قصير'):
            summarize(observations(CYCLE[:10]), 30)

    def test_sparse_coverage_refused(self):
        with self.assertRaisesRegex(ValueError, 'الرصد غير كافٍ'):
            summarize(observations([10 if i % 4 == 0 else None for i in range(120)]), 30)

    def test_tracking_gap_cannot_complete_repetition(self):
        data = summarize(observations([10] * 38 + [95] * 5 + [None] * 9 + [10] * 38), 30)
        self.assertEqual(data['repetitions'], 0)

    def test_angle_spike_and_initial_raised_position_do_not_count(self):
        data = summarize(observations([98] * 6 + [10] * 20 + [115] + [10] * 20), 30)
        self.assertEqual(data['repetitions'], 0)
        self.assertIsNone(data['avg_rep_seconds'])

    def test_elbow_and_shoulder_use_distinct_thresholds(self):
        angles = [8] * 18 + [85] * 6 + [8] * 18
        self.assertEqual(summarize(observations(angles), 30)['repetitions'], 1)
        self.assertEqual(summarize(observations(angles), 30, 'elbow_flexion')['repetitions'], 0)
        self.assertEqual(summarize(observations(CYCLE * 2), 30, 'elbow_flexion')['repetitions'], 2)

    def test_quality_limited_cannot_be_a_comparison_reference(self):
        data = summarize(observations([10] * 26 + [None] * 12 + [10] * 6), 30)
        self.assertEqual(data['data_quality'], 'limited')


class ApiChecks(TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app)
        cls.client.__enter__()
        cls.addClassCleanup(cls.client.__exit__, None, None, None)

    def profile(self):
        patient_id = 'T-' + uuid4().hex
        response = self.client.post('/patients', json={'patient_id': patient_id, 'consent': True})
        self.assertEqual(response.status_code, 200)
        return patient_id, {'Authorization': f'Bearer {response.json()["access_key"]}'}

    def upload(self, patient_id, headers, *, content=b'0' * 2048, name='sample.mp4',
               exercise='arm_raise', consent='true'):
        return self.client.post('/analyze', headers=headers,
                                data={'patient_id': patient_id, 'exercise_id': exercise, 'consent': consent},
                                files={'video': (name, io.BytesIO(content), 'video/mp4')})

    def test_health_exercises_and_local_model(self):
        self.assertEqual(self.client.get('/health').json()['status'], 'ok')
        self.assertEqual({x['id'] for x in self.client.get('/exercises').json()},
                         {'arm_raise', 'shoulder_flexion', 'elbow_flexion'})
        self.assertIn('عارض الحركة', self.client.get('/twin/').text)
        self.assertEqual(self.client.get('/twin/subject.glb').content[:4], b'glTF')

    def test_registration_validates_id_and_consent(self):
        cases = [('id', True, 422), ('ok-demo', False, 400)]
        for patient_id, consent, code in cases:
            with self.subTest(patient_id=patient_id):
                response = self.client.post('/patients', json={'patient_id': patient_id, 'consent': consent})
                self.assertEqual(response.status_code, code)

    def test_access_key_protects_history_report_and_profile(self):
        patient_id, headers = self.profile()
        _, other_headers = self.profile()
        for endpoint in ('sessions', 'therapist-report'):
            url = f'/patients/{patient_id}/{endpoint}'
            self.assertEqual(self.client.get(url).status_code, 403)
            self.assertEqual(self.client.get(url, headers=other_headers).status_code, 403)
            authorized = self.client.get(url, headers=headers)
            self.assertEqual(authorized.status_code, 200)
            self.assertEqual(authorized.headers['cache-control'], 'no-store')
        current = {'patient_id': patient_id, 'consent': True, 'display_name': 'Demo'}
        self.assertEqual(self.client.post('/patients', json=current, headers=other_headers).status_code, 403)
        self.assertEqual(self.client.post('/patients', json=current, headers=headers).status_code, 200)

    def test_unregistered_key_cannot_analyze(self):
        patient_id, _ = self.profile()
        self.assertEqual(self.upload(patient_id, {}).status_code, 403)

    def test_upload_validates_consent_and_exercise(self):
        patient_id, headers = self.profile()
        self.assertEqual(self.upload(patient_id, headers, consent='false').status_code, 400)
        self.assertEqual(self.upload(patient_id, headers, exercise='unsupported').status_code, 400)

    def test_upload_size_and_extension(self):
        patient_id, headers = self.profile()
        self.assertEqual(self.upload(patient_id, headers, content=b'123').status_code, 400)
        self.assertEqual(self.upload(patient_id, headers, name='sample.txt').status_code, 415)
        too_large = {'Content-Length': str(MAX_UPLOAD_BYTES + 100_000)}
        self.assertEqual(self.client.post('/analyze', headers=too_large, content=b'x').status_code, 413)

    def test_corrupt_video_runs_real_decoder(self):
        patient_id, headers = self.profile()
        self.assertEqual(self.upload(patient_id, headers).status_code, 422)
        self.assertEqual(self.client.get(f'/patients/{patient_id}/sessions', headers=headers).json(), [])

    def test_actual_black_video_is_rejected_by_tracking(self):
        import cv2
        import numpy as np

        patient_id, headers = self.profile()
        with TemporaryDirectory() as folder:
            sample = Path(folder) / 'dark.avi'
            writer = cv2.VideoWriter(str(sample), cv2.VideoWriter_fourcc(*'MJPG'), 15, (320, 240))
            self.assertTrue(writer.isOpened())
            black = np.zeros((240, 320, 3), dtype=np.uint8)
            for _ in range(33):
                writer.write(black)
            writer.release()
            response = self.upload(patient_id, headers, name=sample.name, content=sample.read_bytes())
        self.assertEqual(response.status_code, 422)
        self.assertIn('الرصد غير كافٍ', response.json()['detail'])
        self.assertEqual(self.client.get(f'/patients/{patient_id}/sessions', headers=headers).json(), [])

    def test_analysis_saves_only_indicators_and_matches_comparison_side(self):
        patient_id, headers = self.profile()
        first = summarize(observations(CYCLE * 2), 30)
        other_side = summarize(observations(CYCLE * 2, side='right'), 30)
        last = summarize(observations(CYCLE * 3), 30)
        paths = []

        def analyze_fixture(path, exercise_id):
            self.assertTrue(path.is_file())
            self.assertEqual(path.stat().st_size, 2048)
            results = [first, other_side, last]
            paths.append(path)
            return results[len(paths) - 1]

        with patch('app.main.analyze_video', side_effect=analyze_fixture):
            results = [self.upload(patient_id, headers) for _ in range(3)]
        self.assertEqual([r.status_code for r in results], [200, 200, 200])
        a, b, c = [r.json() for r in results]
        self.assertFalse(a['comparison']['has_previous'])
        self.assertFalse(b['comparison']['has_previous'])
        self.assertEqual(c['comparison']['previous_session_id'], a['session_id'])
        self.assertEqual(c['comparison']['reps_delta'], 1)
        self.assertEqual(len(c['motion']['frames']), len(CYCLE) * 3)
        self.assertTrue(all(not path.exists() and not path.parent.exists() for path in paths))
        history = self.client.get(f'/patients/{patient_id}/sessions', headers=headers).json()
        self.assertEqual(len(history), 3)
        self.assertTrue(all('motion' not in item and 'angle_series' not in item for item in history))
        self.assertEqual([item['side'] for item in history], ['left', 'right', 'left'])

    def test_failed_processing_cleans_temp_file(self):
        patient_id, headers = self.profile()
        paths = []

        def fail(path, exercise_id):
            paths.append(path)
            self.assertTrue(path.is_file())
            raise ValueError('test rejection')

        with patch('app.main.analyze_video', side_effect=fail):
            self.assertEqual(self.upload(patient_id, headers).status_code, 422)
        self.assertEqual(len(paths), 1)
        self.assertFalse(paths[0].parent.exists())

    def test_bundled_synthetic_clip_runs_real_pose_without_saving(self):
        with SessionLocal() as db:
            before = db.query(ExerciseSession).count()
        response = self.client.post('/demo/analyze')
        self.assertEqual(response.status_code, 200)
        result = response.json()
        self.assertEqual(result['motion']['source'], 'synthetic_video')
        self.assertEqual(result['repetitions'], 1)
        self.assertGreater(result['coverage'], 0.85)
        self.assertNotIn('session_id', result)
        with SessionLocal() as db:
            self.assertEqual(db.query(ExerciseSession).count(), before)

    def test_existing_data_is_retained_without_an_automatically_claimable_profile(self):
        with SessionLocal() as db:
            db.add(Patient(id='legacy-demo', consent=True))
            db.add(ExerciseSession(patient_id='legacy-demo', exercise_id='arm_raise',
                                   repetitions=1, range_of_motion=80, data_quality='good', feedback='Legacy'))
            db.commit()
        payload = {'patient_id': 'legacy-demo', 'consent': True}
        self.assertEqual(self.client.post('/patients', json=payload).status_code, 403)
        with SessionLocal() as db:
            self.assertEqual(db.query(ExerciseSession).filter_by(patient_id='legacy-demo').count(), 1)
