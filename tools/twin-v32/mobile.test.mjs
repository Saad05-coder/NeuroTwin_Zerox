import {test} from 'node:test';import assert from 'node:assert/strict';import {renderPolicy,capturePolicy,startMessage,freshCapture} from './mobile.mjs';
test('phone auto rendering capped at 30fps and 1.25 dpr',()=>assert.deepEqual(renderPolicy({width:390,dpr:3,touch:true}),{fps:30,pixelRatio:1.25}));
test('desktop auto preserves higher rendering budget',()=>assert.deepEqual(renderPolicy({width:900,dpr:2}),{fps:60,pixelRatio:1.6}));
test('slow auto and explicit economy mode lower pixel ratio',()=>{assert.equal(renderPolicy({slow:true,dpr:3}).pixelRatio,1);assert.equal(renderPolicy({quality:'low',dpr:3}).fps,30);});
test('capture adapts to mobile and network delay',()=>{assert.equal(capturePolicy({mobile:true}).maxEdge,400);assert.equal(capturePolicy({latency:300}).maxEdge,320);assert.equal(capturePolicy({latency:300}).jpegQuality,.65);});
test('local desktop handshake unchanged, remote needs pairing secret',()=>{assert.deepEqual(startMessage('localhost'),{type:'start',consent:true});assert.throws(()=>startMessage('192.168.1.2'));assert.equal(startMessage('192.168.1.2','a'.repeat(32)).token,'a'.repeat(32));});
test('late samples are rejected rather than shown as live',()=>{assert.equal(freshCapture(100,600),true);assert.equal(freshCapture(100,601),false);assert.equal(freshCapture(null,100),false);assert.equal(freshCapture(200,100),false);});
