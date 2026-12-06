import {test} from 'node:test';import assert from 'node:assert/strict';
import {createCoach} from './coach.mjs';import {reference} from './motion.mjs';
const make=(exercise='arm_raise',side='left',target=5)=>createCoach({exercise,side,target,startTime:0});
function harness(exercise='arm_raise',side='left',target=5){const engine=make(exercise,side,target);let t=0;return {engine,feed(angles){for(const a of angles){engine.observe(t,a===null?{}:typeof a==='object'?a:reference(exercise,a));t+=100;}return engine.snapshot();},jump(ms){t+=ms;},now:()=>t};}
const hold=(a,n=7)=>Array(n).fill(a),cycle=[...hold(0),35,60,...hold(105),60,35,...hold(0)];
test('two complete observed cycles, robust ROM and pace',()=>{const h=harness();const s=h.feed([...cycle,...cycle]);assert.equal(s.repetitions,2);assert.ok(s.rom>95);assert.ok(s.pace>0);assert.equal(s.coverage,1);});
test('initial raised position and incomplete return do not count',()=>{const h=harness();assert.equal(h.feed([...hold(100),...hold(0),...hold(100)]).repetitions,0);});
test('one-frame spike and low amplitude oscillation do not count',()=>{const h=harness();assert.equal(h.feed([...hold(0),110,...hold(0),...Array.from({length:60},(_,i)=>10+7*Math.sin(i))]).repetitions,0);});
test('tracking loss cancels incomplete repetition',()=>{const h=harness();assert.equal(h.feed([...hold(0),...hold(105),null,...hold(0)]).repetitions,0);assert.equal(h.feed(cycle).repetitions,1);});
test('large capture time gap resets incomplete cycle',()=>{const h=harness();h.feed([...hold(0),...hold(105)]);h.jump(900);assert.equal(h.feed(hold(0)).repetitions,0);});
test('explicit selected arm cannot be replaced with other arm',()=>{const h=harness();const p=reference('arm_raise',105);delete p[13];assert.equal(h.feed([...hold(0),...hold(p),...hold(0)]).repetitions,0);assert.ok(h.engine.snapshot().coverage<1);});
test('elbow-specific threshold',()=>{const h=harness('elbow_flexion');assert.equal(h.feed([...hold(0),...hold(85),...hold(0)]).repetitions,0);assert.equal(h.feed(cycle).repetitions,1);});
test('forward raise reference geometry is processed',()=>{const h=harness('shoulder_flexion','right');assert.equal(h.feed(cycle).repetitions,1);});
test('target completion freezes results',()=>{const h=harness('arm_raise','left',1);const a=h.feed(cycle);assert.equal(a.status,'complete');assert.equal(a.repetitions,1);assert.deepEqual(h.feed(cycle),a);});
test('manual stop freezes session',()=>{const h=harness();h.feed(hold(0));const s=h.engine.finish(h.now());assert.equal(s.status,'stopped');assert.deepEqual(h.feed(cycle),s);});
test('duplicate and backward timestamps are ignored',()=>{const e=make();e.observe(100,reference('arm_raise',0));e.observe(100,reference('arm_raise',100));e.observe(99,{});assert.equal(e.snapshot().samples,1);});
test('short session has no reported ROM or pace',()=>{const h=harness();const s=h.feed([0,0,null]);assert.equal(s.rom,null);assert.equal(s.pace,null);assert.equal(s.coverage,2/3);});
test('five minute cap, invalid configuration and explicit stale reset',()=>{const h=harness();h.feed([...hold(0),...hold(105)]);h.engine.gap();assert.equal(h.feed(hold(0)).repetitions,0);assert.equal(h.engine.observe(300000,{}).status,'stopped');assert.throws(()=>make('unknown'));});
