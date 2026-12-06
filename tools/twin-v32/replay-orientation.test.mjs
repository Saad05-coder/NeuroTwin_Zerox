import test from 'node:test';import assert from 'node:assert/strict';import {detectReplayRoll,rotateReplay} from './replay-orientation.mjs';import {reference,angleFor} from './motion.mjs';
const ids=[11,12,23,24];const clip=(roll,n=10)=>({ids,frames:Array.from({length:n},()=>({points:ids.map(k=>rotateReplay(reference('arm_raise',70),roll)[k])}))});
test('upright left unchanged',()=>assert.equal(detectReplayRoll(clip(0)),0));
test('clockwise and anticlockwise clips corrected',()=>{for(const r of [90,-90])assert.equal(detectReplayRoll(clip(r)),-r);});
test('mixed posture and low evidence are not auto corrected',()=>{const m=clip(90);m.frames.push(...clip(0,6).frames);assert.equal(detectReplayRoll(m),0);assert.equal(detectReplayRoll(clip(90,3)),0);});
test('correction preserves relative geometry and angles',()=>{const p=reference('arm_raise',70);for(const r of [90,-90,180]){const q=rotateReplay(p,r);assert.ok(Math.abs(angleFor(q,'left','arm_raise')-angleFor(p,'left','arm_raise'))<1e-8);assert.deepEqual(rotateReplay(q,r===180?180:-r),p);}});
test('empty frames and missing points remain absent',()=>{assert.equal(detectReplayRoll(null),0);assert.deepEqual(rotateReplay({},90),{});});
