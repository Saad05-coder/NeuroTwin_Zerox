// Pure streaming exercise counter. No camera, network, persistence or clinical scoring.
import {angleFor} from './motion.mjs';
import {createAdaptiveCoach} from './adaptive-coach.mjs';
export const TARGETS=Object.freeze({arm_raise:5,shoulder_flexion:5,elbow_flexion:6});
const LIMITS={arm_raise:[25,80],shoulder_flexion:[25,80],elbow_flexion:[25,88]};
export const MAX_GAP_MS=500;
const median=a=>{const s=[...a].sort((a,b)=>a-b);return s.length===2?(s[0]+s[1])/2:s[Math.floor(s.length/2)];};
function quantile(a,p){const s=[...a].sort((a,b)=>a-b),x=(s.length-1)*p,i=Math.floor(x);return s[i]+(s[Math.min(i+1,s.length-1)]-s[i])*(x-i);}
const round=(x,n=1)=>Number(x.toFixed(n));
export function createCoach({exercise,side,target=TARGETS[exercise],startTime=0,mode='standard',excursion=40}={}){
 if(!Object.hasOwn(LIMITS,exercise)||!['left','right'].includes(side)||!Number.isInteger(target)||target<1||target>30||!Number.isFinite(startTime))throw Error('invalid coach configuration');
 if(mode==='adaptive')return createAdaptiveCoach({exercise,side,target,startTime,excursion});
 if(mode!=='standard')throw Error('invalid coach mode');
 const [low,high]=LIMITS[exercise];let state='seek_low',status='active',last=null,hold=null,holdCount=0,departure=null,window=[],angles=[],durations=[],samples=0,valid=0,latest=null,ended=null;
 function resetCycle(){state='seek_low';hold=null;holdCount=0;departure=null;window=[];}
 function gap(){if(status==='active'){resetCycle();latest=null;}}
 function snapshot(){return {exercise,side,target,status,phase:state,repetitions:durations.length,angle:latest,rom:angles.length>=15?round(quantile(angles,.95)-quantile(angles,.05)):null,pace:durations.length?round(durations.reduce((a,b)=>a+b,0)/durations.length,2):null,coverage:samples?valid/samples:null,validFrames:valid,samples,elapsed:Math.max(0,((ended??last??startTime)-startTime)/1000)};}
 function finish(now,statusValue='stopped'){if(status==='active'){status=statusValue;ended=Number.isFinite(now)?Math.max(now,last??startTime):last??startTime;latest=null;}return snapshot();}
 function observe(t,p){if(status!=='active'||!Number.isFinite(t)||t<startTime||(last!==null&&t<=last))return snapshot();if(t-startTime>=300000)return finish(t,'stopped');if(last!==null&&t-last>MAX_GAP_MS)gap();last=t;samples++;
 const a=angleFor(p||{},side,exercise);if(a===null||!Number.isFinite(a)||a<0||a>180){gap();return snapshot();}
 latest=a;valid++;angles.push(a);window.push(a);if(window.length>3)window.shift();const x=median(window);
 if(state==='ready'){if(x>low){departure=t;state='seek_high';hold=null;holdCount=0;}return snapshot();}
 const qualifies=state==='seek_high'?x>=high:x<=low;
 // Raw and filtered values must agree while confirming an endpoint.
 if(!qualifies||(state==='seek_high'?a<high:a>low)){hold=null;holdCount=0;return snapshot();}
 if(hold===null){hold=t;holdCount=1;}else holdCount++;
 if(t-hold<250||holdCount<3)return snapshot();
 if(state==='seek_low')state='ready';else if(state==='seek_high')state='return';else if(state==='return'){if(departure!==null)durations.push((t-departure)/1000);state='ready';departure=null;}
 hold=null;holdCount=0;if(durations.length>=target)finish(t,'complete');return snapshot();
 }
 return {observe,gap,snapshot,finish,isActive:()=>status==='active',startTime};
}
