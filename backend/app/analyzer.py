"""NeuroTwin motion engine: estimated 3D geometry, quality gates and rep FSM."""
from dataclasses import dataclass
from pathlib import Path
from statistics import median
from typing import Optional
import math
import tempfile

POSE_POINTS = (0, 11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28)
SIDES = {'left': (11, 13, 15, 23), 'right': (12, 14, 16, 24)}
THRESHOLDS = {'arm_raise': (25, 80), 'shoulder_flexion': (25, 80), 'elbow_flexion': (25, 88)}

@dataclass
class Observation:
    t: float
    angles: dict
    points: dict


def _angle(a, b, c) -> Optional[float]:
    if not (len(a) == len(b) == len(c)):
        return None
    u = [x-y for x,y in zip(a,b)]
    v = [x-y for x,y in zip(c,b)]
    n = math.hypot(*u)*math.hypot(*v)
    if not math.isfinite(n) or n < 1e-9:
        return None
    return math.degrees(math.acos(max(-1., min(1., sum(x*y for x,y in zip(u,v))/n))))


def _valid(a):
    return isinstance(a, (int,float)) and math.isfinite(a) and 0 <= a <= 180


def _percentile(values, p):
    s = sorted(values)
    x = (len(s)-1)*p
    i = int(x)
    return s[i] + (s[min(i+1,len(s)-1)]-s[i])*(x-i)


def _metrics(obs, side, exercise_id):
    low, high = THRESHOLDS[exercise_id]
    trace = [(o.t, o.angles.get(side)) for o in obs]
    valid = [a for _,a in trace if _valid(a)]
    state = 'seek_low'
    hold = None
    start = None
    durations = []
    prev = None
    window = []
    for t,a in trace:
        if not _valid(a) or (prev is not None and t-prev > .20):
            state, hold, start = 'seek_low', None, None
            window.clear()
        prev = t
        if not _valid(a):
            continue
        window.append(a)
        window = window[-3:]
        a = median(window)
        if state == 'ready':
            if a > low:
                start, state, hold = t, 'seek_high', None
            continue
        condition = a >= high if state == 'seek_high' else a <= low
        if not condition:
            hold = None
            continue
        if hold is None:
            hold = t
        if t-hold+1e-9 < .25:
            continue
        if state == 'seek_low':
            state = 'ready'
        elif state == 'seek_high':
            state = 'return'
        elif state == 'return':
            if start is not None:
                durations.append(t-start)
            state, start = 'ready', None
        hold = None
    return {'repetitions': len(durations), 'range_of_motion': round(_percentile(valid,.95)-_percentile(valid,.05),1) if valid else None,
            'avg_rep_seconds': round(sum(durations)/len(durations),2) if durations else None,
            'coverage': len(valid)/len(obs) if obs else 0., 'valid_frames': len(valid)}


def summarize(observations, fps, exercise_id='arm_raise'):
    if exercise_id not in THRESHOLDS:
        raise ValueError('التمرين غير مدعوم.')
    obs = list(observations)
    if len(obs)<2 or obs[-1].t-obs[0].t<1.5:
        raise ValueError('الفيديو قصير جدًا لإتمام القياس.')
    if any(not math.isfinite(o.t) for o in obs) or any(b.t<=a.t for a,b in zip(obs,obs[1:])):
        raise ValueError('التوقيت غير صالح.')
    bilateral = {s: _metrics(obs,s,exercise_id) for s in SIDES}
    # Prefer the most observable side, then the side with more complete movements.
    side = max(SIDES, key=lambda s:(bilateral[s]['coverage'],bilateral[s]['repetitions'],bilateral[s]['range_of_motion'] or 0))
    m = bilateral[side]
    if m['coverage']<.5 or m['valid_frames']<15:
        raise ValueError('الرصد غير كافٍ. أظهر الجذع والذراع بوضوح.')
    quality = 'good' if m['coverage']>=.85 else 'limited'
    trace = [[round(o.t,4), o.angles.get(side) if _valid(o.angles.get(side)) else None] for o in obs]
    frames = [{'t':round(o.t,4),'angle':a,'points':[o.points.get(k) for k in POSE_POINTS]} for o,(_,a) in zip(obs,trace)]
    return {**m,'side':side,'bilateral':bilateral,'data_quality':quality,
            'angle_series':trace,'keyframes_3d':frames,
            'motion':{'source':'observed_video','coordinate_space':'mediapipe_world_meters','points':list(POSE_POINTS),'fps':round((len(obs)-1)/(obs[-1].t-obs[0].t),3),'frames':frames},
            'feedback':f"رُصدت {m['repetitions']} تكرارات بمدى حركة تقديري {m['range_of_motion']}°. المؤشرات ليست تقييمًا سريريًا."}


def analyze_video(video, exercise_id='arm_raise'):
    """Accept a path owned by caller, or legacy bytes (temporary file owned here)."""
    if isinstance(video,(bytes,bytearray)):
        with tempfile.TemporaryDirectory(prefix='neurotwin-') as folder:
            path = Path(folder)/'clip.mp4'
            path.write_bytes(video)
            return analyze_video(path,exercise_id)
    if exercise_id not in THRESHOLDS:
        raise ValueError('التمرين غير مدعوم.')
    try:
        import cv2
        import mediapipe as mp
    except ImportError as exc:
        raise ValueError('مكتبات تحليل الفيديو غير متوفرة.') from exc
    cap = cv2.VideoCapture(str(video))
    try:
        if not cap.isOpened():
            raise ValueError('تعذر فتح الفيديو.')
        fps = cap.get(cv2.CAP_PROP_FPS)
        if not math.isfinite(fps) or not 1<=fps<=120:
            raise ValueError('معدل إطارات الفيديو غير صالح.')
        step=max(1,round(fps/15))
        obs=[]
        with mp.solutions.pose.Pose(model_complexity=1, min_detection_confidence=.5,min_tracking_confidence=.5) as model:
            i=0
            while True:
                ok,frame=cap.read()
                if not ok: break
                if i/fps>=60:
                    raise ValueError('مدة الفيديو تتجاوز دقيقة واحدة.')
                t=i/fps
                i+=1
                if (i-1)%step: continue
                h,w=frame.shape[:2]
                if max(h,w)>640:
                    scale=640/max(h,w)
                    frame=cv2.resize(frame,(max(1,round(w*scale)),max(1,round(h*scale))))
                result=model.process(cv2.cvtColor(frame,cv2.COLOR_BGR2RGB))
                points={}; angles={}
                if result.pose_world_landmarks and result.pose_landmarks:
                    world=result.pose_world_landmarks.landmark
                    image=result.pose_landmarks.landmark
                    for k in POSE_POINTS:
                        p=world[k]; q=image[k]
                        if q.visibility>=.6 and 0<=q.x<=1 and 0<=q.y<=1 and all(math.isfinite(x) for x in (p.x,p.y,p.z)):
                            points[k]=[round(p.x,5),round(p.y,5),round(p.z,5)]
                    for side,(s,e,w,h) in SIDES.items():
                        needed=(s,e,w) if exercise_id=='elbow_flexion' else (s,e,h)
                        if all(k in points for k in needed):
                            a,b,c=(points[k] for k in needed) if exercise_id=='elbow_flexion' else (points[h],points[s],points[e])
                            angle=_angle(a,b,c)
                            if angle is not None:
                                angles[side]=round(180-angle if exercise_id=='elbow_flexion' else angle,2)
                obs.append(Observation(t,angles,points))
        return summarize(obs,fps,exercise_id)
    finally:
        cap.release()
