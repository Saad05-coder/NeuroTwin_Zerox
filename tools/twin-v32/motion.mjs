// Pure replay logic: no rendering, no network, no patient storage.
export const EDGES=[[11,12],[11,13],[13,15],[12,14],[14,16],[11,23],[12,24],[23,24],[23,25],[25,27],[24,26],[26,28],[11,0],[12,0]];
export const UPPER=[11,12,13,14,15,16,23,24];
export const LOWER=[25,26,27,28];
export const validPoint=p=>Array.isArray(p)&&p.length===3&&p.every(v=>typeof v==='number'&&Number.isFinite(v)&&Math.abs(v)<10);
export function parseMotion(m){
 if(!m||m.coordinate_space!=='mediapipe_world_meters'||!['observed_video','synthetic_video'].includes(m.source)||!Array.isArray(m.points)||!Array.isArray(m.frames)||m.points.length<1||m.points.length>33||m.frames.length<2||m.frames.length>4000) return null;
 if(new Set(m.points).size!==m.points.length||!m.points.every(k=>Number.isInteger(k)&&k>=0&&k<=32))return null;
 const start=m.frames[0]?.t; if(!Number.isFinite(start))return null; let prev=-Infinity;const frames=[];
 for(const f of m.frames){if(!f||!Number.isFinite(f.t)||f.t<=prev||!Array.isArray(f.points)||f.points.length!==m.points.length)return null;prev=f.t;frames.push({t:f.t-start,angle:Number.isFinite(f.angle)&&f.angle>=0&&f.angle<=180?f.angle:null,points:f.points.map(p=>validPoint(p)?p.map((x,i)=>i===0?x:-x):null)});}
 if(frames.at(-1).t>61)return null;return {source:m.source,ids:m.points.slice(),frames,duration:frames.at(-1).t};
}
export function sample(m,time){if(!m||!Number.isFinite(time))return {p:{},angle:null};let t=Math.max(0,Math.min(m.duration,time)),lo=0,hi=m.frames.length-1;while(lo<hi){const mid=(lo+hi)>>1;if(m.frames[mid].t<t)lo=mid+1;else hi=mid;}
 const b=m.frames[lo];let a=m.frames[Math.max(0,lo-1)];if(Math.abs(b.t-t)<1e-6||lo===0)a=b;const dt=b.t-a.t;if(dt>.20)return {p:{},angle:null};const r=dt?(t-a.t)/dt:0,p={};m.ids.forEach((id,i)=>{const u=a.points[i],v=b.points[i];if(u&&v)p[id]=u.map((x,j)=>x+(v[j]-x)*r);});return {p,angle:a.angle!==null&&b.angle!==null?a.angle+(b.angle-a.angle)*r:null};}
export const has=(p,ids)=>ids.every(id=>validPoint(p[id]));
export const sub=(a,b)=>a.map((x,i)=>x-b[i]);
export function jointAngle(a,b,c){if(![a,b,c].every(validPoint))return null;const u=sub(a,b),v=sub(c,b),n=Math.hypot(...u)*Math.hypot(...v);if(n<1e-9)return null;return Math.acos(Math.max(-1,Math.min(1,u.reduce((s,x,i)=>s+x*v[i],0)/n)))*180/Math.PI;}
export function angleFor(p,side,exercise){const [s,e,w,h]=side==='left'?[11,13,15,23]:[12,14,16,24];if(exercise==='elbow_flexion'){const a=jointAngle(p[s],p[e],p[w]);return a===null?null:180-a;}return jointAngle(p[h],p[s],p[e]);}
// Reference poses are explicitly illustrative, never inserted into recorded motion.
export function reference(exercise,angle=0){const p={0:[0,.69,.045],11:[.19,.43,0],12:[-.19,.43,0],23:[.13,0,0],24:[-.13,0,0],25:[.13,-.39,0],26:[-.13,-.39,0],27:[.13,-.79,0],28:[-.13,-.79,0]};const r=angle*Math.PI/180;for(const [s,e,w,sign] of [[11,13,15,1],[12,14,16,-1]]){const dir=exercise==='elbow_flexion'?[0,-1,0]:exercise==='shoulder_flexion'?[0,-Math.cos(r),Math.sin(r)]:[sign*Math.sin(r),-Math.cos(r),0];p[e]=p[s].map((x,i)=>x+dir[i]*.28);const fore=exercise==='elbow_flexion'?[0,-Math.cos(r),Math.sin(r)]:dir;p[w]=p[e].map((x,i)=>x+fore[i]*.25);}return p;}
