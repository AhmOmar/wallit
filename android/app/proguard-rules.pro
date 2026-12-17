# قواعد R8 لنسخة النشر. Flutter و RevenueCat يضيفان قواعدهما تلقائياً.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**
-keepattributes *Annotation*
# إزالة رسائل السجل من نسخة النشر
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
}
# النسخ الاحتياطي التلقائي: WorkManager بيشغّل الـ Worker باسمه
-keep class com.wallit.wallit.backup.BackupWorker { *; }
# قراءة الإيصالات (ML Kit): بنستخدم نموذج الحروف اللاتينية بس، والنماذج التانية مش متضمنة.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
