import {validPoint,UPPER,has} from './motion.mjs';
import {capturePolicy,startMessage,freshCapture} from './mobile.mjs';
export function decodeLive(message){
 if(!message||message.type!=='pose'||!message.points||typeof message.points!=='object')return null;
 const p={};for(const [k,v] of Object.entries(message.points)){if(!/^(0|[1-9]|[12][0-9]|3[0-2])$/.test(k)||!validPoint(v))continue;p[k]=[v[0],-v[1],-v[2]];}return p;
}
export function liveSample(p,received,now){return p&&Number.isFinite(received)&&now-received<=700?p:{};}
export function cameraController({video,onPose,onState,getFacing=()=>'user',getToken=()=>'',isMobile=()=>false}){
 let stream=null,socket=null,timer=null,epoch=0,pending=false,timeout=null,capturedAt=null,latency=0,canvas=document.createElement('canvas');
 const ctx=canvas.getContext('2d',{alpha:false});
 function stop(message='توقفت الكاميرا.'){epoch++;clearTimeout(timer);clearTimeout(timeout);pending=false;capturedAt=null;if(socket){socket.onclose=socket.onerror=socket.onmessage=null;socket.close();socket=null;}stream?.getTracks().forEach(t=>t.stop());stream=null;video.srcObject=null;video.hidden=true;onPose(null);onState(false,message);}
 async function start(){stop('جارٍ طلب إذن الكاميرا…');const id=epoch;latency=0;onState(true,'جارٍ طلب إذن الكاميرا…');try{
   if(!navigator.mediaDevices?.getUserMedia)throw Error('الكاميرا تحتاج اتصالاً آمنًا (HTTPS أو localhost).');
   const hello=startMessage(location.hostname,getToken());const facing=getFacing()==='environment'?'environment':'user';
   const s=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:facing},width:{ideal:640},height:{ideal:480},frameRate:{ideal:15,max:30}},audio:false});
   if(id!==epoch){s.getTracks().forEach(t=>t.stop());return;}
   stream=s;video.style.transform=(s.getVideoTracks()[0]?.getSettings().facingMode||facing)==='user'?'scaleX(-1)':'none';s.getVideoTracks().forEach(track=>track.addEventListener('ended',()=>{if(id===epoch)stop('توقفت الكاميرا. أعد تشغيلها عند الاستعداد.');},{once:true}));video.srcObject=s;video.hidden=false;await video.play();if(id!==epoch)return;
   const url=new URL('/live/pose',location.href);url.protocol=location.protocol==='https:'?'wss:':'ws:';
   socket=new WebSocket(url);socket.onopen=()=>{if(id!==epoch)return;socket.send(JSON.stringify(hello));onState(true,'جارٍ تشغيل محرك الرصد…');};
   socket.onerror=()=>{if(id===epoch)stop('تعذر الاتصال بمحرك الرصد المباشر.');};socket.onclose=()=>{if(id===epoch)stop('انتهى اتصال الرصد المباشر.');};
   timeout=setTimeout(()=>{if(id===epoch)stop('انتهت مهلة بدء الرصد.');},12000);
   const schedule=()=>{if(id===epoch)timer=setTimeout(capture,capturePolicy({mobile:isMobile(),latency}).interval);};
   function capture(){if(id!==epoch||pending||socket?.readyState!==WebSocket.OPEN)return;if(!video.videoWidth||!video.videoHeight){schedule();return;}const policy=capturePolicy({mobile:isMobile(),latency});const ratio=Math.min(1,policy.maxEdge/Math.max(video.videoWidth,video.videoHeight));const w=Math.max(1,Math.round(video.videoWidth*ratio)),h=Math.max(1,Math.round(video.videoHeight*ratio));if(canvas.width!==w)canvas.width=w;if(canvas.height!==h)canvas.height=h;ctx.drawImage(video,0,0,canvas.width,canvas.height);capturedAt=performance.now();pending=true;canvas.toBlob(blob=>{if(id!==epoch)return;if(socket?.readyState!==WebSocket.OPEN){stop('انتهى اتصال الرصد المباشر.');return;}if(!blob||blob.size>200000){pending=false;schedule();return;}socket.send(blob);timeout=setTimeout(()=>{if(id===epoch)stop('انتهت مهلة تحليل الإطار.');},5000);},'image/jpeg',policy.jpegQuality);}
   socket.onmessage=event=>{if(id!==epoch)return;let d;try{d=JSON.parse(event.data);}catch{return;}clearTimeout(timeout);if(d.type==='ready'){onState(true,'أظهر الجذع والذراعين أمام الكاميرا.');schedule();return;}if(d.type==='error'){stop('تعذر تشغيل محرك الرصد.');return;}const p=decodeLive(d);if(p===null){stop('استجابة الرصد غير صالحة.');return;}pending=false;const now=performance.now();latency=latency?latency*.75+(now-capturedAt)*.25:now-capturedAt;const fresh=freshCapture(capturedAt,now);onPose(fresh?p:null,capturedAt);onState(true,!fresh?'الاتصال بطيء؛ لم تُعرض عينة متأخرة.':has(p,UPPER)?'الرصد المباشر متصل':'الرصد غير مكتمل؛ أظهر الجذع والذراعين.');schedule();};
 }catch(e){if(id===epoch)stop(e.name==='NotAllowedError'?'لم يُمنح إذن الكاميرا.':e.message||'تعذر تشغيل الكاميرا.');}}
 return {start,stop};
}
