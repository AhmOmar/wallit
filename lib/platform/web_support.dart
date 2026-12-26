/// الحاجات اللي بتختلف بين الموبايل ونسخة الويب (PWA): قاعدة البيانات، القفل، والتثبيت.
library;

export 'web_support_stub.dart' if (dart.library.js_interop) 'web_support_web.dart';
