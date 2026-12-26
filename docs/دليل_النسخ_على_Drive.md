# إعداد رفع النسخ الاحتياطية على Google Drive

التطبيق بيرفع النسخ على Drive بتاع كل مستخدم بصلاحية `drive.file`: بيشوف ويعدّل الملفات اللي هو رفعها بس، مش باقي الـ Drive.
الصلاحية دي مش "حساسة" عند جوجل، فمش محتاجة مراجعة أمنية مدفوعة.

عشان جوجل يسمح للتطبيق بالرفع، لازم مرة واحدة تعمل مشروع في Google Cloud وتعرّفه على التطبيق.

## 1. هات بصمة مفتاح التوقيع (SHA-1)
- ادخل على تبويب **Actions** في المستودع، وافتح آخر بناء ناجح.
- في الملخص هتلاقي ملاحظة اسمها **SHA-1 لـ Google Cloud**، انسخ القيمة (شكلها `AB:CD:...`).
- النسختين (الشخصية والبيع المباشر) متوقّعين بنفس المفتاح، فالبصمة دي واحدة للاتنين.

## 2. اعمل مشروع وفعّل Drive API
1. ادخل على https://console.cloud.google.com واعمل مشروع جديد باسم `Walletak`.
2. من **APIs & Services ← Library** دوّر على **Google Drive API** واضغط **Enable**.

## 3. شاشة الموافقة (Google Auth Platform)
1. من **Google Auth Platform ← Branding**: اسم التطبيق `Walletak` وإيميل الدعم بتاعك.
2. **Audience**: اختار **External**، وبعدين اضغط **Publish app** عشان يبقى **In production**.
   - لو سبته Testing: لازم تضيف كل مستخدم بالاسم، والربط بيقع كل 7 أيام.
3. **Data Access ← Add or remove scopes**: ضيف `.../auth/drive.file`.

## 4. اعمل Client لأندرويد
1. **Google Auth Platform ← Clients ← Create client**.
2. النوع **Android**.
3. Package name: `com.wallit.wallit`
4. SHA-1: البصمة اللي نسختها من خطوة 1.
5. اضغط Create. مش محتاج تحط أي كود أو ملف في التطبيق.

## 5. جرّب
في التطبيق: **المزيد ← النسخ الاحتياطي التلقائي ← ربط**، اختار حسابك ووافق، وبعدين فعّل النسخ التلقائي.
أول نسخة هتترفع على طول في فولدر **WaLLIt Backups** على Drive.

لو ظهرت رسالة "ربط Google Drive لسه متظبطش في Google Cloud"، يبقى الـ SHA-1 أو اسم الباكدج مش مطابقين، أو التغيير لسه مأخدش وقته (ممكن ياخد دقايق).

## ملاحظة مهمة للنسخة الشخصية
النسخة الشخصية كانت متوقّعة بمفتاح تجربة بيتغير مع كل بناء، ودلوقتي بقت بالمفتاح الثابت.
أول مرة بس هتحتاج تمسح النسخة القديمة من الموبايل قبل ما تنزّل الجديدة، فاعمل الأول **عمل نسخة احتياطية** وابعتها لنفسك،
وبعد التثبيت استخدم **استرجاع نسخة احتياطية**. بعد كده التحديثات هتنزل فوق بعض عادي.

## الحالة الحالية (اتعمل)
- المشروع: `gen-lang-client-0214583364` (Default Gemini Project).
- Drive API متفعّل، و Android client باسم "WaLLIt Android" (`com.wallit.wallit` + SHA-1 بتاع المفتاح الثابت).
- شاشة الموافقة باسم WaLLIt، بصلاحية `drive.file`، و **In production**.
- الصفحة الرئيسية وسياسة الخصوصية على Firebase Hosting (موقع `wallit-app-eg`):
  https://wallit-app-eg.web.app و https://wallit-app-eg.web.app/privacy
  ملفاتهم في فولدر `site/`، وتترفع بـ `npx firebase-tools deploy --only hosting --project gen-lang-client-0214583364`.
