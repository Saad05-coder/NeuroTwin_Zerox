# NeuroTwin – رفيق الحركة | النموذج الأولي لفريق Zerox

هذا مشروع أولي قابل للتشغيل والتطوير، وليس جهازًا طبيًا ولا أداة تشخيص.

## مكونات المشروع
- `backend/`: خادم Python + FastAPI، وتحليل الفيديو باستخدام MediaPipe Pose عند توفره.
- `mobile/`: مصدر تطبيق Flutter للأندرويد وiOS.
- قاعدة البيانات الافتراضية SQLite لتسهيل التجربة المحلية. يمكن استخدام PostgreSQL بتغيير `DATABASE_URL`.
- الفيديو يعالج مؤقتًا ولا يُحفظ ضمن سجل الجلسات. تُحفظ المؤشرات فقط.

## 1) تشغيل الخادم على Windows

افتح PowerShell داخل مجلد `backend` ثم نفّذ:

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

افتح توثيق API:
`http://127.0.0.1:8000/docs`

إذا منع PowerShell تفعيل البيئة الافتراضية، نفّذ:
`Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`

## 2) تشغيل تطبيق Flutter

تأكد من تثبيت Flutter وAndroid Studio أو توصيل هاتف مع تفعيل USB debugging.

من مجلد `mobile`:
```powershell
flutter create . --platforms=android,ios
flutter pub add http image_picker
flutter run
```

مهم: عدّل `apiBaseUrl` في `mobile/lib/main.dart`:
- محاكي Android: `http://10.0.2.2:8000`
- هاتف حقيقي: استخدم عنوان IP للحاسوب على شبكة Wi-Fi نفسها، مثل `http://192.168.1.5:8000`
- لا تستخدم `127.0.0.1` من الهاتف؛ لأنه يشير إلى الهاتف نفسه.

## 3) اختبار الخادم دون التطبيق
بعد تشغيل الخادم، افتح `/docs` وجرب:
- `GET /health`
- `GET /exercises`
- `POST /patients`
- `POST /analyze` باستخدام multipart/form-data: `patient_id`, `exercise_id`, `consent=true`, `video`

## طريقة التحليل وحدوده
يستخرج النظام نقاط الجسم من الفيديو عبر MediaPipe Pose، ثم يستخدم قواعد حسابية أولية لتقدير عدد دورات رفع الذراع ومدى الحركة. هذا التنفيذ تجريبي ويتأثر بوضع الكاميرا والإضاءة وظهور الجسم ومعدل الإطارات. لا يُستخدم لاتخاذ قرار علاجي، ولا يقيس جودة الحركة الطبية أو يثبت تحسن المريض.

## بيانات الدخول والخصوصية
لا توجد كلمات مرور أو مصادقة إنتاجية في هذه النسخة. استخدم معرفات تجريبية فقط. لا ترفع فيديوهات أو بيانات مرضى حقيقيين. موافقة الاستخدام في النموذج الأولي ليست بديلًا عن موافقة أخلاقية/قانونية معتمدة.

## قبل العرض
1. شغّل الخادم.
2. اختبر `/health` و`/exercises`.
3. شغّل Flutter واضبط عنوان الخادم.
4. سجّل فيديو تجريبيًا واضحًا لشخص بالغ يؤدي رفع الذراع، مع ظهور الجسم والذراع.
5. جرّب التحليل، ثم جرّب فيديو مظلمًا للتحقق من رسالة الفشل.
6. صوّر مقطع العرض بنفسكم بعد التأكد من التشغيل.

## ملفات مهمة
- `backend/app/analyzer.py`: منطق MediaPipe والحسابات.
- `backend/app/main.py`: نقاط API.
- `backend/app/database.py`: حفظ المرضى والجلسات.
- `mobile/lib/main.dart`: واجهة Flutter.
