package com.wallit.wallit

import android.annotation.SuppressLint
import android.provider.Settings
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.wallit.wallit.backup.AutoBackup
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// FlutterFragmentActivity مطلوبة لقفل التطبيق بالبصمة (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var pendingConnect: MethodChannel.Result? = null

    // شاشة جوجل اللي بتطلب موافقة المستخدم على رفع النسخ على Drive (أول مرة بس).
    private val consent = registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { res ->
        try {
            onAuthorized(Identity.getAuthorizationClient(this).getAuthorizationResultFromIntent(res.data))
        } catch (e: Exception) {
            finishConnect(error = "اتلغى ربط حساب جوجل")
        }
    }

    private fun connectDrive(result: MethodChannel.Result) {
        pendingConnect?.success(null)
        pendingConnect = result
        Identity.getAuthorizationClient(this).authorize(AutoBackup.authRequest)
            .addOnSuccessListener { r ->
                if (r.hasResolution()) {
                    consent.launch(IntentSenderRequest.Builder(r.pendingIntent!!.intentSender).build())
                } else {
                    onAuthorized(r)
                }
            }
            .addOnFailureListener { e ->
                val code = (e as? ApiException)?.statusCode
                finishConnect(
                    error = if (code == 10) "ربط Google Drive لسه متظبطش في Google Cloud للنسخة دي من التطبيق"
                    else "مش قادر أوصل لحساب جوجل، اتأكد من النت",
                )
            }
    }

    private fun onAuthorized(r: AuthorizationResult) {
        val token = r.accessToken ?: return finishConnect(error = "اتلغى ربط حساب جوجل")
        io.execute {
            AutoBackup.connected(this, token)
            runOnUiThread { finishConnect() }
        }
    }

    private fun finishConnect(error: String? = null) {
        val result = pendingConnect ?: return
        pendingConnect = null
        if (error == null) result.success(AutoBackup.config(this)) else result.error("drive", error, null)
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
                "connectDrive" -> connectDrive(result)
                "disconnectDrive" -> {
                    AutoBackup.disconnect(this)
                    result.success(AutoBackup.config(this))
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
