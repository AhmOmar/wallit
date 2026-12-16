package com.wallit.wallit

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import com.wallit.wallit.backup.AutoBackup
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// FlutterFragmentActivity مطلوبة لقفل التطبيق بالبصمة (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null

    // اختيار فولدر النسخ التلقائي مرة واحدة، مع صلاحية دائمة للكتابة فيه.
    private val pickFolder = registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri: Uri? ->
        val result = pendingPick
        pendingPick = null
        if (uri == null) {
            result?.success(null)
            return@registerForActivityResult
        }
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
            AutoBackup.setFolder(this, uri)
            result?.success(AutoBackup.config(this))
        } catch (e: Exception) {
            result?.error("folder", "مش قادر أستخدم الفولدر ده، اختار فولدر تاني", null)
        }
    }

    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // معرّف الجهاز لربط الترخيص به: ثابت مع مسح التطبيق وإعادة تثبيته.
        MethodChannel(messenger, "wallit/device").setMethodCallHandler { call, result ->
            if (call.method == "androidId") {
                result.success(Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID))
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, "wallit/backup").setMethodCallHandler { call, result ->
            when (call.method) {
                "config" -> result.success(AutoBackup.config(this))
                "update" -> {
                    AutoBackup.update(this, call.arguments as Map<*, *>)
                    result.success(AutoBackup.config(this))
                }
                "pickFolder" -> {
                    pendingPick?.success(null)
                    pendingPick = result
                    pickFolder.launch(null)
                }
                "runNow", "runIfDue" -> io.execute {
                    try {
                        if (call.method == "runNow") AutoBackup.runNow(this) else AutoBackup.runIfDue(this)
                        runOnUiThread { result.success(AutoBackup.config(this)) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("backup", e.message ?: "تعذر عمل النسخة", AutoBackup.config(this)) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
