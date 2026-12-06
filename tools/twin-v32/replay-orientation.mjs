// One constant display-plane rotation per clip. Never changes measurements or live pose.
export function detectReplayRoll(m){
 if(!m?.ids||!m?.frames)return 0;
 const ids=[11,12,23,24].map(k=>m.ids.indexOf(k));if(ids.some(i=>i<0))return 0;
 let total=0,pos=0,neg=0;
 for(const f of m.frames){const [a,b,c,d]=ids.map(i=>f.points[i]);if(![a,b,c,d].every(p=>Array.isArray(p)&&p.length===3&&p.every(Number.isFinite)))continue;
  const x=(a[0]+b[0]-c[0]-d[0])/2,y=(a[1]+b[1]-c[1]-d[1])/2,z=(a[2]+b[2]-c[2]-d[2])/2;
  const length=Math.hypot(x,y,z);if(length<.12)continue;total++;
  if(Math.abs(x)/length>=.8&&Math.abs(y)/length<=.35){if(x>0)pos++;else neg++;}
 }
 if(total<5)return 0;
 return pos/total>=.8?90:neg/total>=.8?-90:0;
}
export function rotateReplay(p,deg){if(![90,-90,180].includes(deg))return p;return Object.fromEntries(Object.entries(p).map(([k,[x,y,z]])=>[k,deg===90?[-y,x,z]:deg===-90?[y,-x,z]:[-x,-y,z]]));}
