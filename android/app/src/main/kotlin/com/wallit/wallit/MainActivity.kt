package com.wallit.wallit

import android.annotation.SuppressLint
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity مطلوبة لقفل التطبيق بالبصمة (local_auth).
class MainActivity : FlutterFragmentActivity() {
    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // معرّف الجهاز لربط الترخيص به: ثابت مع مسح التطبيق وإعادة تثبيته.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wallit/device").setMethodCallHandler { call, result ->
            if (call.method == "androidId") {
                result.success(Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID))
            } else {
                result.notImplemented()
            }
        }
    }
}
