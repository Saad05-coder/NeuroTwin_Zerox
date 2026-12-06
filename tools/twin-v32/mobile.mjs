// Pure mobile rendering / camera policy. Never modifies motion measurements.
export function renderPolicy({quality='auto',width=800,dpr=1,touch=false,slow=false}={}){
 const mobile=touch||width<=600;
 const cap=quality==='low'?1:quality==='high'?2:slow?1:mobile?1.25:1.6;
 return {pixelRatio:Math.min(Math.max(.5,dpr),cap),fps:quality==='low'||(quality==='auto'&&(mobile||slow))?30:60};
}
export function capturePolicy({mobile=false,latency=0}={}){
 return {maxEdge:latency>240?320:mobile?400:480,jpegQuality:latency>240?.65:.75,interval:mobile?90:100};
}
export function isLocalViewer(host){return host==='localhost'||host==='127.0.0.1';}
export function startMessage(host,token=''){
 if(isLocalViewer(host))return {type:'start',consent:true};
 if(typeof token!=='string'||!/^[-_A-Za-z0-9]{24,64}$/.test(token))throw Error('أدخل رمز الاتصال من الحاسوب.');
 return {type:'start',consent:true,token};
}
export function freshCapture(captured,now,maxAge=500){return Number.isFinite(captured)&&Number.isFinite(now)&&now>=captured&&now-captured<=maxAge;}
