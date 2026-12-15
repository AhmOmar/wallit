# قواعد R8 لنسخة النشر. Flutter و RevenueCat يضيفان قواعدهما تلقائياً.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**
-keepattributes *Annotation*
# إزالة رسائل السجل من نسخة النشر
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
}
