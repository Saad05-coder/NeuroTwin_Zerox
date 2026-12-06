import {setupCareSave} from './care-save.mjs';
import {createCoach,TARGETS,MAX_GAP_MS} from './coach.mjs';
import {angleFor} from './motion.mjs';
import {ADAPTIVE_GAP_MS} from './adaptive-coach.mjs';
const exercises={arm_raise:'رفع الذراع الجانبي',shoulder_flexion:'رفع الذراع للأمام',elbow_flexion:'ثني وبسط المرفق'};
const phases={calibrating:'ثبّت ذراعك في وضع البداية المريح حتى تكتمل المعايرة.',seek_low:'ابدأ من وضع الراحة المريح.',ready:'جاهز لرصد الحركة.',seek_high:'جارٍ رصد الحركة الصاعدة.',return:'جارٍ رصد العودة إلى وضع البداية.'};
export function coachUI({getExercise,onExercise}){
 const $=id=>document.getElementById(id);let engine=null,camera=false,fresh=false,last=null,previousReps=0,lastSpeech=-Infinity,lastAngle=null;
 const care=setupCareSave($);const plan=care?.plan;const active=()=>engine?.isActive()??false;
 const setting=()=>$('coachSensitivity')?.value??'40';
 const gapLimit=()=>setting()==='standard'?MAX_GAP_MS:ADAPTIVE_GAP_MS;
 function cancelVoice(){if('speechSynthesis' in window)window.speechSynthesis.cancel();}
 function voice(){return 'speechSynthesis' in window?window.speechSynthesis.getVoices().find(v=>v.localService&&/^ar(?:-|_|$)/i.test(v.lang)):null;}
 function say(text,force=false){const v=voice();if(!$('coachVoice').checked||!v)return;const now=performance.now();if(!force&&now-lastSpeech<1800)return;lastSpeech=now;cancelVoice();const u=new SpeechSynthesisUtterance(text);u.voice=v;u.lang=v.lang;u.rate=.9;window.speechSynthesis.speak(u);}
 function voiceState(){const v=voice();$('coachVoice').disabled=!v;if(!v){$('coachVoice').checked=false;cancelVoice();}$('coachVoiceStatus').textContent=v?'الصوت اختياري':'لا يتوفر صوت عربي محلي؛ الإرشاد النصي متاح.';}
 if('speechSynthesis' in window)window.speechSynthesis.addEventListener('voiceschanged',voiceState);voiceState();
 $('coachVoice').onchange=()=>{if(!$('coachVoice').checked)cancelVoice();else say('الإرشاد الصوتي مفعّل.',true);};
 function render(){const s=engine?.snapshot(),ex=$('coachExercise').value,goal=plan?.target??TARGETS[ex];$('coachStart').disabled=!camera||!fresh||active();$('coachStop').disabled=!active();$('coachExercise').disabled=active()||!!plan;$('coachArm').disabled=active()||!!plan;if($('coachSensitivity'))$('coachSensitivity').disabled=active();if($('coachAngle'))$('coachAngle').textContent=lastAngle===null?'—':`${lastAngle.toFixed(1)}°`;if($('coachThreshold'))$('coachThreshold').textContent=s?.threshold==null?(setting()==='standard'?(ex==='elbow_flexion'?'88°':'80°'):'—'):s.threshold>180?'غير قابل للرصد من وضع البداية':`${s.threshold}°`;$('coachReps').textContent=`${s?.repetitions??0} / ${s?.target??goal}`;$('coachProgress').max=s?.target??goal;$('coachProgress').value=s?.repetitions??0;$('coachROM').textContent=s?.rom==null?'—':`${s.rom}°`;$('coachPace').textContent=s?.pace==null?'—':`${s.pace} ث`;$('coachCoverage').textContent=s?.coverage==null?'—':`${Math.round(s.coverage*100)}%`;$('coachElapsed').textContent=s?`${Math.floor(s.elapsed)} ث`:'—';
 const message=!s?(camera?(fresh?'اختر التمرين والذراع ثم ابدأ جلسة الرصد.':'أظهر الذراع والجذع أمام الكاميرا.'):'شغّل الكاميرا للبدء.'):s.status==='complete'?'اكتمل العدد التجريبي؛ أوقف الكاميرا عند الانتهاء.':s.status==='stopped'?'انتهت جلسة الرصد؛ النتائج غير محفوظة تلقائيًا.':s.phase==='calibrating'&&fresh?phases.calibrating:s.angle===null?'الرصد غير مكتمل؛ لم تُحتسب الحركة المنقطعة.':s.phase==='seek_high'&&s.threshold!=null?`جارٍ رصد الحركة؛ الحد التجريبي ${s.threshold}°. لا تتجاوز المدى المريح.`:phases[s.phase];$('coachHint').textContent=message;
 care?.update(s,setting());if(s&&s.repetitions>previousReps){say(s.status==='complete'?'اكتمل العدد التجريبي.':`تم رصد التكرار رقم ${s.repetitions}.`,s.status==='complete');previousReps=s.repetitions;}
 }
 function stop(){if(active())engine.finish(performance.now());cancelVoice();render();}
 function setCamera(running){camera=running;if(!running){fresh=false;last=null;lastAngle=null;stop();}render();}
 function pose(p,t){if(!camera||!p||!Number.isFinite(t)){fresh=false;lastAngle=null;engine?.gap();render();return;}last=performance.now();if(last-t>MAX_GAP_MS){fresh=false;lastAngle=null;engine?.gap();render();return;}lastAngle=angleFor(p,$('coachArm').value,$('coachExercise').value);fresh=lastAngle!==null;if(active())engine.observe(t,p);render();}
 function tick(now){if(camera&&last!==null&&now-last>gapLimit()){last=null;fresh=false;lastAngle=null;engine?.gap();render();}if(active()&&now-engine.startTime>=300000)stop();}
 $('coachStart').onclick=()=>{if(!camera||!fresh||active())return;const ex=$('coachExercise').value;onExercise(ex);care?.begin();engine=createCoach({exercise:ex,side:$('coachArm').value,target:plan?.target??TARGETS[ex],startTime:performance.now(),mode:setting()==='standard'?'standard':'adaptive',excursion:setting()==='standard'?40:Number(setting())});previousReps=0;lastSpeech=-Infinity;render();say('بدأ رصد التمرين. تحرّك ضمن المدى المريح لك.',true);};$('coachStop').onclick=stop;
 $('coachExercise').onchange=()=>{if(active()||plan)return;care?.reset();engine=null;fresh=false;lastAngle=null;onExercise($('coachExercise').value);render();};$('coachArm').onchange=()=>{if(!active()&&!plan){care?.reset();engine=null;fresh=false;lastAngle=null;render();}};if($('coachSensitivity'))$('coachSensitivity').onchange=()=>{if(!active()){care?.reset();engine=null;render();}};
 function syncExercise(ex){if(active()||plan)return;if(Object.hasOwn(exercises,ex)&&$('coachExercise').value!==ex){$('coachExercise').value=ex;care?.reset();engine=null;fresh=false;lastAngle=null;render();}}
 function show(visible){$('coachPanel').hidden=!visible;if(!visible)stop();}
 if(plan){$('coachExercise').value=plan.exercise;$('coachArm').value=plan.side;}else syncExercise(getExercise());render();return {pose,tick,setCamera,syncExercise,show,active,stop};
}
