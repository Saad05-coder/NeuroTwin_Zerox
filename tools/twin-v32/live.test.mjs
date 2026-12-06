import {test} from 'node:test';import assert from 'node:assert/strict';import {decodeLive,liveSample} from './live.mjs';
test('world coordinates use existing replay convention',()=>assert.deepEqual(decodeLive({type:'pose',points:{11:[1,2,3]}}),{11:[1,-2,-3]}));
test('bad point and unknown ID omitted',()=>assert.deepEqual(decodeLive({type:'pose',points:{11:[1,2],33:[1,2,3],12:[1,2,Infinity]}}),{}));
test('no pose and bad protocol are distinct',()=>{assert.deepEqual(decodeLive({type:'pose',points:{}}),{});assert.equal(decodeLive({type:'ready'}),null);});
test('stale pose disappears after deadline',()=>{const p={11:[1,2,3]};assert.equal(liveSample(p,100,800),p);assert.deepEqual(liveSample(p,100,801),{});});
