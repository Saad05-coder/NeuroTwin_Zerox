import test from 'node:test';import assert from 'node:assert/strict';import {parseMotion,sample,reference,angleFor,has,UPPER} from './motion.mjs';
const pack=(frames)=>({coordinate_space:'mediapipe_world_meters',source:'observed_video',points:[11,13],frames});const f=(t,p,a=0)=>({t,angle:a,points:p});
test('coordinates and exact endpoints',()=>{const m=parseMotion(pack([f(2,[[1,2,3],[0,0,0]]),f(2.1,[[2,3,4],[0,0,0]],90)]));assert.deepEqual(sample(m,0).p[11],[1,-2,-3]);assert.equal(sample(m,m.duration).angle,90);});
test('interpolation between valid samples',()=>{const m=parseMotion(pack([f(0,[[0,0,0],[0,0,0]]),f(.1,[[2,4,6],[0,0,0]],100)]));assert.deepEqual(sample(m,.05).p[11],[1,-2,-3]);assert.equal(sample(m,.05).angle,50);});
test('occlusion is not filled',()=>{const m=parseMotion(pack([f(0,[[0,0,0],null]),f(.1,[[2,4,6],[1,2,3]])]));assert.equal(sample(m,.05).p[13],undefined);});
test('large timing gap never interpolated',()=>{const m=parseMotion(pack([f(0,[[0,0,0],[0,0,0]]),f(.5,[[2,4,6],[1,2,3]])]));assert.deepEqual(sample(m,.25).p,{});});
test('malformed time and coordinate space rejected',()=>{assert.equal(parseMotion(pack([f(0,[]),f(0,[])])),null);assert.equal(parseMotion({...pack([]),coordinate_space:'2d'}),null);});
test('reference is geometrically distinct by exercise',()=>{const a=reference('arm_raise',90),b=reference('shoulder_flexion',90),c=reference('elbow_flexion',90);assert.ok(has(a,UPPER));assert.notDeepEqual(a[13],b[13]);assert.ok(Math.abs(angleFor(c,'left','elbow_flexion')-90)<1e-6);});
