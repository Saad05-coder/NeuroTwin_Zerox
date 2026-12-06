"""Standalone motion checks extracted unchanged from the original eval_suite."""
from unittest import TestCase, main
from app.analyzer import Observation, POSE_POINTS, _angle, summarize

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



if __name__ == "__main__":
    main()

