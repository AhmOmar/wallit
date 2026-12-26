package com.wallit.wallit

import android.Manifest
import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.content.pm.PackageManager
import android.provider.Settings
import android.provider.Telephony
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.wallit.wallit.backup.AutoBackup
import com.wallit.wallit.notify.BankNotificationListener
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// FlutterFragmentActivity مطلوبة لقفل التطبيق بالبصمة (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var pendingConnect: MethodChannel.Result? = null
    private var pendingSmsPermission: MethodChannel.Result? = null

    // صلاحية قراءة رسايل البنوك (نسخ البيع المباشر والشخصية بس، نسخة Google Play مبتطلبهاش).
    private val smsPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        smsAsked = true
        pendingSmsPermission?.success(granted)
        pendingSmsPermission = null
    }
    private var smsAsked = false

    /// حالة مصادر العمليات: رسايل SMS وإشعارات التطبيقات.
    /// blocked = طلبنا الصلاحية وأندرويد رفضها من غير ما يسأل (غالباً "الإعدادات المقيدة" للتطبيقات
    /// اللي اتسطبت برّه Google Play، أو المستخدم رفض قبل كده)، فلازم تتفتح من إعدادات التطبيق.
    private fun sourcesStatus() = mapOf(
        "supported" to smsDeclared(),
        "granted" to smsGranted(),
        "blocked" to (smsDeclared() && !smsGranted() && smsAsked &&
            !shouldShowRequestPermissionRationale(Manifest.permission.READ_SMS)),
        "notifications" to BankNotificationListener.isEnabled(this),
        "sdk" to Build.VERSION.SDK_INT,
        "manufacturer" to Build.MANUFACTURER.lowercase(),
    )

    private fun smsDeclared(): Boolean = try {
        packageManager.getPackageInfo(packageName, PackageManager.GET_PERMISSIONS)
            .requestedPermissions?.contains(Manifest.permission.READ_SMS) == true
    } catch (e: Exception) {
        false
    }

    private fun smsGranted() = checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    /// رسايل الوارد من [since] (ملي ثانية)، الأحدث أولاً، بحد أقصى [limit].
    private fun readInbox(since: Long, limit: Int): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>()
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.DATE} > ?",
            arrayOf(since.toString()),
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            while (c.moveToNext() && out.size < limit) {
                out.add(mapOf(
                    "sender" to (c.getString(0) ?: ""),
                    "body" to (c.getString(1) ?: ""),
                    "date" to c.getLong(2),
                ))
            }
        }
        return out
    }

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

        MethodChannel(messenger, "wallit/sms").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(sourcesStatus())
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "openNotificationSettings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= 30) {
                        Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                            Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                            ComponentName(this, BankNotificationListener::class.java).flattenToString(),
                        )
                    } else {
                        Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                    }
                    try {
                        startActivity(intent)
                    } catch (e: Exception) {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    }
                    result.success(null)
                }
                "notifications" -> {
                    val since = (call.argument<Number>("since") ?: 0).toLong()
                    result.success(BankNotificationListener.read(this, since))
                }
                "requestPermission" -> {
                    if (!smsDeclared()) return@setMethodCallHandler result.success(false)
                    if (smsGranted()) return@setMethodCallHandler result.success(true)
                    pendingSmsPermission?.success(false)
                    pendingSmsPermission = result
                    smsPermission.launch(Manifest.permission.READ_SMS)
                }
                "inbox" -> {
                    if (!smsGranted()) return@setMethodCallHandler result.error("sms", "مفيش صلاحية قراءة الرسايل", null)
                    val since = (call.argument<Number>("since") ?: 0).toLong()
                    val limit = call.argument<Int>("limit") ?: 2000
                    io.execute {
                        try {
                            val list = readInbox(since, limit)
                            runOnUiThread { result.success(list) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("sms", e.message ?: "تعذر قراءة الرسايل", null) }
                        }
                    }
                }
                else -> result.notImplemented()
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
