import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createCoach} from './coach.mjs';
import {reference} from './motion.mjs';
function harness({side='left',exercise='arm_raise',excursion=40,target=5,dt=100}={}){
 const e=createCoach({side,exercise,mode:'adaptive',excursion,target,startTime:0});let t=0;
 return {e,feed(a){for(const x of a){e.observe(t,x===null?{}:typeof x==='object'?x:reference(exercise,x));t+=dt;}return e.snapshot();},jump(ms){t+=ms;}};
}
const hold=(x,n=6)=>Array(n).fill(x);
const cycle=[20,35,48,55,49,35,20,7,5,5];
test('continuous short raises count without a long peak hold',()=>{const h=harness();assert.equal(h.feed([...hold(5),...cycle,...cycle]).repetitions,2);});
test('calibration relative to nonzero comfortable baseline',()=>{const h=harness();const s=h.feed([...hold(35),...cycle.map(x=>x+30)]);assert.ok(Math.abs(s.baseline-35)<10);assert.equal(s.repetitions,1);});
test('smaller selected excursion works without changing strict mode',()=>{const a=harness({excursion:30}),b=harness({excursion:60});const seq=[...hold(5),20,31,40,43,37,25,10,5,5];assert.equal(a.feed(seq).repetitions,1);assert.equal(b.feed(seq).repetitions,0);});
test('one high frame and small oscillations do not count',()=>{const h=harness();assert.equal(h.feed([...hold(5),95,5,5,...Array.from({length:50},(_,i)=>5+8*Math.sin(i))]).repetitions,0);});
test('missing frame invalidates cycle and preserves starting baseline',()=>{const h=harness();const a=h.feed([...hold(5),20,50,55,null,...hold(5)]);assert.equal(a.repetitions,0);assert.ok(a.baseline!==null);assert.equal(h.feed(cycle).repetitions,1);});
test('large timing gap invalidates cycle',()=>{const h=harness();h.feed([...hold(5),20,50,55]);h.jump(900);assert.equal(h.feed(hold(5)).repetitions,0);});
test('slower valid mobile samples can complete a cycle',()=>{const h=harness({dt:320});assert.equal(h.feed([...hold(5),20,50,55,20,5,5]).repetitions,1);});
test('selected arm cannot be replaced by the opposite one',()=>{const h=harness({side:'right'});const p=reference('arm_raise',60);delete p[14];assert.equal(h.feed([...hold(5),20,p,p,...hold(5)]).repetitions,0);});
test('elbow and forward exercises use corresponding angles',()=>{for(const exercise of ['elbow_flexion','shoulder_flexion']){const h=harness({exercise});assert.equal(h.feed([...hold(5),...cycle]).repetitions,1);}});
test('incomplete return and initial elevated pose do not count',()=>{const h=harness();assert.equal(h.feed([...hold(95),...hold(5),...hold(95)]).repetitions,0);const j=harness();assert.equal(j.feed([...hold(5),20,55,55,35,35,35]).repetitions,0);});
test('target completion freezes metrics',()=>{const h=harness({target:1});const s=h.feed([...hold(5),...cycle]);assert.equal(s.status,'complete');assert.deepEqual(h.feed(cycle),s);});
