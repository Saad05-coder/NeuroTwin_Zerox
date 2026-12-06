// Streaming, baseline-relative counting. Provisional engineering thresholds,
// not prescribed therapeutic targets. Missing observations never complete a rep.
import {angleFor} from './motion.mjs';
export const ADAPTIVE_GAP_MS=750;
export const EXCURSIONS=[30,40,60];
const median=a=>{const s=[...a].sort((x,y)=>x-y);return (s[Math.floor((s.length-1)/2)]+s[Math.floor(s.length/2)])/2;};
const quantile=(a,p)=>{const s=[...a].sort((x,y)=>x-y),i=(s.length-1)*p,k=Math.floor(i);return s[k]+(s[Math.min(k+1,s.length-1)]-s[k])*(i-k);};
const round=(x,n=1)=>Number(x.toFixed(n));
export function createAdaptiveCoach({exercise,side,target,startTime,excursion=40}){
 if(!EXCURSIONS.includes(excursion))throw Error('invalid motion excursion');
 let phase='calibrating',status='active',baseline=null,last=null,ended=null,latest=null,samples=0,valid=0,rest=[],angles=[],durations=[],departure=null,hold=null,holdCount=0,peak=null;
 const clearHold=()=>{hold=null;holdCount=0;};
 function gap(){if(status!=='active')return;phase=baseline===null?'calibrating':'seek_low';latest=null;departure=null;peak=null;rest=[];clearHold();}
 function snapshot(){return {exercise,side,target,status,phase,repetitions:durations.length,angle:latest,baseline:baseline===null?null:round(baseline),excursion,threshold:baseline===null?null:round(baseline+excursion),peak:peak===null?null:round(peak),rom:angles.length>=15?round(quantile(angles,.95)-quantile(angles,.05)):null,pace:durations.length?round(durations.reduce((a,b)=>a+b,0)/durations.length,2):null,coverage:samples?valid/samples:null,validFrames:valid,samples,elapsed:Math.max(0,((ended??last??startTime)-startTime)/1000)};}
 function finish(t,value='stopped'){if(status==='active'){status=value;ended=Number.isFinite(t)?Math.max(t,last??startTime):last??startTime;latest=null;}return snapshot();}
 function confirmed(t,condition){if(!condition){clearHold();return false;}if(hold===null){hold=t;holdCount=1;}else holdCount++;return holdCount>=2&&t-hold>=80;}
 function observe(t,p){
  if(status!=='active'||!Number.isFinite(t)||t<startTime||(last!==null&&t<=last))return snapshot();
  if(t-startTime>=300000)return finish(t);
  if(last!==null&&t-last>ADAPTIVE_GAP_MS)gap();last=t;samples++;
  const a=angleFor(p||{},side,exercise);if(!Number.isFinite(a)||a<0||a>180){gap();return snapshot();}
  latest=a;valid++;
  if(baseline===null){
   rest.push([t,a]);while(rest.length>1&&(t-rest[0][0]>1000||Math.max(...rest.map(v=>v[1]))-Math.min(...rest.map(v=>v[1]))>10))rest.shift();
   if(rest.length>=3&&t-rest[0][0]>=250){baseline=median(rest.map(v=>v[1]));angles.push(...rest.map(v=>v[1]));rest=[];phase='ready';}
   return snapshot();
  }
  angles.push(a);const delta=a-baseline;
  if(phase==='seek_low'){if(confirmed(t,Math.abs(delta)<=15)){phase='ready';clearHold();}return snapshot();}
  if(phase==='ready'){if(delta>15){departure=t;peak=a;phase='seek_high';clearHold();}else return snapshot();}
  if(phase==='seek_high'){
   peak=Math.max(peak??a,a);
   if(confirmed(t,delta>=excursion)){phase='return';clearHold();}
   else if(Math.abs(delta)<=15){phase='ready';departure=null;peak=null;clearHold();}
  }else if(phase==='return'){
   peak=Math.max(peak??a,a);
   if(confirmed(t,Math.abs(delta)<=15)){
    if(departure!==null&&t-departure>=500)durations.push((t-departure)/1000);
    phase='ready';departure=null;peak=null;clearHold();if(durations.length>=target)return finish(t,'complete');
   }
  }
  return snapshot();
 }
 return {observe,gap,snapshot,finish,isActive:()=>status==='active',startTime};
}
