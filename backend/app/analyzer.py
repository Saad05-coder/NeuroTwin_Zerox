import math
import tempfile
import os
from typing import Optional


def _angle_at_shoulder(hip, shoulder, wrist) -> Optional[float]:
    """Calculates the 2D angle (in degrees) between torso (shoulder->hip) and arm (shoulder->wrist)."""
    a = (hip[0] - shoulder[0], hip[1] - shoulder[1])
    b = (wrist[0] - shoulder[0], wrist[1] - shoulder[1])
    na = math.hypot(*a)
    nb = math.hypot(*b)
    if na == 0 or nb == 0:
        return None
    dot = a[0] * b[0] + a[1] * b[1]
    cosine = max(-1.0, min(1.0, dot / (na * nb)))
    return math.degrees(math.acos(cosine))


def _smooth_angles(angles: list[float], window: int = 3) -> list[float]:
    """Applies a simple moving average filter to reduce frame-to-frame pose jitter."""
    if len(angles) < window:
        return angles
    smoothed = []
    half = window // 2
    for i in range(len(angles)):
        start = max(0, i - half)
        end = min(len(angles), i + half + 1)
        smoothed.append(sum(angles[start:end]) / (end - start))
    return smoothed


def analyze_video(video_bytes: bytes, exercise_id: str = "arm_raise") -> dict:
    """
    Analyzes home rehabilitation exercise videos using MediaPipe Pose.
    Returns repetition count, approximate range of motion (ROM), smoothness/tempo score,
    data quality indicator, and actionable Arabic guidance.
    Raises ValueError when the video cannot be decoded or landmarks are unclear.
    """
    try:
        import cv2
        import mediapipe as mp
    except Exception as exc:
        raise ValueError("مكتبات تحليل الفيديو غير جاهزة. تحقق من تثبيت المتطلبات.") from exc

    suffix = ".mp4"
    fd, path = tempfile.mkstemp(suffix=suffix)
    os.close(fd)
    try:
        with open(path, "wb") as f:
            f.write(video_bytes)

        cap = cv2.VideoCapture(path)
        if not cap.isOpened():
            raise ValueError("تعذر فتح الفيديو. جرّب ملف MP4 أو MOV صالحًا.")

        fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
        if fps <= 0 or fps > 120:
            fps = 30.0

        # Sample ~15 frames per second to ensure fast (<30s) processing while keeping temporal precision
        step = max(1, int(round(fps / 15.0)))

        pose = mp.solutions.pose
        raw_angles: list[float] = []
        wrist_rel_heights: list[float] = []
        timestamps: list[float] = []
        valid_frames = 0
        sampled_frames = 0
        frame_count = 0

        # Thresholds tuned per exercise type
        raise_margin = 0.04 if exercise_id == "arm_raise" else 0.02

        with pose.Pose(
            static_image_mode=False,
            model_complexity=1,
            enable_segmentation=False,
            min_detection_confidence=0.55,
            min_tracking_confidence=0.55,
        ) as model:
            while frame_count < 2400:
                ok, frame = cap.read()
                if not ok:
                    break
                frame_count += 1
                if (frame_count - 1) % step != 0:
                    continue

                sampled_frames += 1
                # Resize large frames for faster inference without losing landmark accuracy
                h, w = frame.shape[:2]
                if max(h, w) > 640:
                    scale = 640.0 / max(h, w)
                    frame = cv2.resize(frame, (int(w * scale), int(h * scale)))

                rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
                result = model.process(rgb)
                if not result.pose_landmarks:
                    continue

                lm = result.pose_landmarks.landmark
                choices = [
                    (
                        pose.PoseLandmark.LEFT_HIP.value,
                        pose.PoseLandmark.LEFT_SHOULDER.value,
                        pose.PoseLandmark.LEFT_WRIST.value,
                    ),
                    (
                        pose.PoseLandmark.RIGHT_HIP.value,
                        pose.PoseLandmark.RIGHT_SHOULDER.value,
                        pose.PoseLandmark.RIGHT_WRIST.value,
                    ),
                ]
                selected = None
                best_vis = 0.0
                for hi, si, wi in choices:
                    vis = min(lm[hi].visibility, lm[si].visibility, lm[wi].visibility)
                    if vis >= 0.55 and vis > best_vis:
                        best_vis = vis
                        selected = (hi, si, wi)

                if selected is None:
                    continue

                hi, si, wi = selected
                hip = (lm[hi].x, lm[hi].y)
                shoulder = (lm[si].x, lm[si].y)
                wrist = (lm[wi].x, lm[wi].y)

                angle = _angle_at_shoulder(hip, shoulder, wrist)
                if angle is None:
                    continue

                valid_frames += 1
                raw_angles.append(angle)
                # Positive value means wrist is above shoulder (since y=0 is top of image)
                wrist_rel_heights.append(shoulder[1] - wrist[1])
                timestamps.append(frame_count / fps)

        cap.release()

        if valid_frames < 8:
            raise ValueError(
                "لم تظهر نقاط الجسم بوضوح كافٍ. حسّن الإضاءة وأظهر الجذع والذراع كاملين ثم أعد التسجيل."
            )

        angles = _smooth_angles(raw_angles, window=3)

        # Hysteresis + minimum hold duration (debounce) to prevent false rep counts from tremor/jitter
        reps = 0
        phase = "down"
        up_enter_time: Optional[float] = None
        rep_durations: list[float] = []
        last_cycle_start = timestamps[0] if timestamps else 0.0

        up_threshold = raise_margin
        down_threshold = -0.01  # Hysteresis band prevents rapid toggling around shoulder level

        for rel_h, t in zip(wrist_rel_heights, timestamps):
            if phase == "down" and rel_h > up_threshold:
                phase = "up"
                up_enter_time = t
            elif phase == "up" and rel_h < down_threshold:
                # Require at least 0.35s in raised state to filter accidental spikes
                if up_enter_time is not None and (t - up_enter_time) >= 0.35:
                    reps += 1
                    rep_durations.append(round(t - last_cycle_start, 2))
                    last_cycle_start = t
                phase = "down"
                up_enter_time = None

        # Use 5th and 95th percentile bounds when enough frames exist to ignore single-frame outliers
        sorted_angles = sorted(angles)
        if len(sorted_angles) >= 12:
            low_idx = max(0, int(0.05 * len(sorted_angles)))
            high_idx = min(len(sorted_angles) - 1, int(0.95 * len(sorted_angles)))
            rom = round(max(0.0, sorted_angles[high_idx] - sorted_angles[low_idx]), 1)
        else:
            rom = round(max(angles) - min(angles), 1)

        valid_ratio = (valid_frames / sampled_frames) if sampled_frames > 0 else 0.0
        quality = "good" if (valid_frames >= 20 and valid_ratio >= 0.45) else "limited"

        avg_pace = round(sum(rep_durations) / len(rep_durations), 1) if rep_durations else None

        if quality == "good" and reps > 0:
            feedback = (
                f"تم رصد {reps} تكرارات بمدى حركة تقريبي {rom}°"
                + (f" ومتوسط زمن {avg_pace} ثانية للتكرار." if avg_pace else ".")
                + " حافظ على ثبات الكاميرا عند مقارنة الجلسات."
            )
        elif quality == "good" and reps == 0:
            feedback = (
                "تم تتبع الجسم بوضوح، لكن لم تُكتمل دورة رفع وخفض كاملة للذراع. "
                "ارفع الذراع أعلى مستوى الكتف ثم أعدها ببطء."
            )
        else:
            feedback = (
                "جودة التتبع محدودة بسبب الإضاءة أو زاوية التصوير؛ "
                "أعد التسجيل بإضاءة أفضل وظهور الجذع والذراع كاملين."
            )

        return {
            "repetitions": reps,
            "range_of_motion": rom,
            "avg_rep_seconds": avg_pace,
            "data_quality": quality,
            "feedback": feedback,
            "valid_frames": valid_frames,
        }
    finally:
        try:
            os.remove(path)
        except OSError:
            pass
