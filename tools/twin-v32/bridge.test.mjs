import test from 'node:test';
import assert from 'node:assert/strict';
import {parentOriginFor,createReceiver} from './bridge.mjs';
const viewer='http://127.0.0.1:8080',origin='http://localhost:8081',parent={};
const payload={type:'neurotwin-motion',exercise:'arm_raise',motion:{source:'observed_video',coordinate_space:'mediapipe_world_meters',points:[11,13],frames:[{t:0,angle:0,points:[[0,0,0],[0,1,0]]},{t:.1,angle:90,points:[[0,0,0],[1,0,0]]}]}};
function receiver(){const calls=[];return {calls,receive:createReceiver({origin,parent,receive:(...x)=>calls.push(x)})};}
const event=(data=payload,more={})=>({source:parent,origin,data:JSON.stringify(data),...more});
test('explicit local parent origin survives missing referrer',()=>{assert.equal(parentOriginFor(viewer,origin,''),origin);assert.equal(parentOriginFor(viewer,null,origin+'/'),origin);assert.equal(parentOriginFor(viewer,'https://example.org',''),null);});
test('accept valid analyzed motion and ignore retries',()=>{const r=receiver();assert.equal(r.receive(event()),'accepted');assert.equal(r.receive(event()),'duplicate');assert.equal(r.calls.length,1);assert.equal(r.calls[0][1].duration,.1);});
test('wrong source and origin rejected',()=>{const r=receiver();assert.equal(r.receive(event(payload,{source:{}})),'ignored');assert.equal(r.receive(event(payload,{origin:'https://example.org'})),'ignored');assert.equal(r.calls.length,0);});
test('no video distinct from rejected motion',()=>{const r=receiver();assert.equal(r.receive(event({type:'neurotwin-motion'})),'empty');assert.equal(r.receive(event({...payload,motion:{}})),'invalid-motion');assert.equal(r.calls[1][2],'invalid-motion');});
test('a new analyzed session replaces old motion',()=>{const r=receiver();assert.equal(r.receive(event()),'accepted');assert.equal(r.receive(event({...payload,exercise:'elbow_flexion'})),'accepted');assert.equal(r.calls.length,2);});
