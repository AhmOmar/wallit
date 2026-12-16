package com.wallit.wallit.backup

import android.content.Context
import android.content.SharedPreferences
import android.database.sqlite.SQLiteDatabase
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import com.google.android.gms.tasks.Tasks

/**
 * النسخ الاحتياطي التلقائي: يرفع ملف قاعدة البيانات على Google Drive بتاع المستخدم
 * (فولدر "WaLLIt Backups") حسب الجدول.
 * الإعدادات محفوظة هنا في أندرويد عشان الـ Worker يشتغل في الخلفية من غير Flutter.
 */
object AutoBackup {
    private const val PREFS = "wallit_auto_backup"
    private const val WORK_NAME = "wallit-auto-backup"
    const val FILE_PREFIX = "wallit-auto-"
    const val FILE_EXT = ".wallit"

    fun prefs(ctx: Context): SharedPreferences = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun schedule(p: SharedPreferences) = BackupSchedule(
        p.getString("frequency", BackupSchedule.WEEKLY)!!,
        p.getInt("weekday", Calendar.FRIDAY),
        p.getInt("dayOfMonth", 1),
    )

    /** الإعدادات والحالة لشاشة Flutter. */
    fun config(ctx: Context): Map<String, Any?> {
        val p = prefs(ctx)
        val last = p.getLong("lastRun", 0L)
        val enabled = p.getBoolean("enabled", false)
        return mapOf(
            "enabled" to enabled,
            "account" to p.getString("account", null),
            "folderName" to DriveClient.FOLDER_NAME,
            "frequency" to p.getString("frequency", BackupSchedule.WEEKLY),
            "weekday" to p.getInt("weekday", Calendar.FRIDAY),
            "dayOfMonth" to p.getInt("dayOfMonth", 1),
            "keep" to p.getInt("keep", 10),
            "lastRun" to if (last == 0L) null else last,
            "lastFile" to p.getString("lastFile", null),
            "lastError" to p.getString("lastError", null),
            "nextRun" to if (enabled) schedule(p).nextRun(Calendar.getInstance(), last).timeInMillis else null,
        )
    }

    fun update(ctx: Context, args: Map<*, *>) {
        prefs(ctx).edit().apply {
            (args["enabled"] as? Boolean)?.let { putBoolean("enabled", it) }
            (args["frequency"] as? String)?.let { putString("frequency", it) }
            (args["weekday"] as? Number)?.let { putInt("weekday", it.toInt()) }
            (args["dayOfMonth"] as? Number)?.let { putInt("dayOfMonth", it.toInt()) }
            (args["keep"] as? Number)?.let { putInt("keep", it.toInt()) }
            (args["dbPath"] as? String)?.let { putString("dbPath", it) }
        }.commit()
        ensureScheduled(ctx)
    }

    val authRequest: AuthorizationRequest
        get() = AuthorizationRequest.builder().setRequestedScopes(listOf(Scope(DriveClient.SCOPE))).build()

    /** بعد ما المستخدم يوافق: يحفظ الإيميل ويعتبر Drive مربوط. يتنده من خيط خلفي. */
    fun connected(ctx: Context, token: String) {
        val email = DriveClient(token).email() ?: "Google Drive"
        prefs(ctx).edit().putString("account", email).remove("lastError").commit()
    }

    fun disconnect(ctx: Context) {
        prefs(ctx).edit().remove("account").remove("driveFolderId").putBoolean("enabled", false).commit()
        ensureScheduled(ctx)
    }

    /** توكن Drive من غير ما نسأل المستخدم (يشتغل في الخلفية لو سبق ووافق). */
    private fun silentToken(ctx: Context): String {
        val r = try {
            Tasks.await(Identity.getAuthorizationClient(ctx).authorize(authRequest), 60, TimeUnit.SECONDS)
        } catch (e: Exception) {
            throw IllegalStateException("مش قادر أوصل لحساب جوجل، اتأكد من النت")
        }
        if (r.hasResolution()) throw IllegalStateException("محتاج تربط حساب جوجل تاني")
        return r.accessToken ?: throw IllegalStateException("محتاج تربط حساب جوجل تاني")
    }

    /** يشغّل/يوقف الفحص الدوري في الخلفية حسب الإعدادات. */
    fun ensureScheduled(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        if (prefs(ctx).getBoolean("enabled", false)) {
            val net = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
            val req = PeriodicWorkRequestBuilder<BackupWorker>(4, TimeUnit.HOURS).setConstraints(net).build()
            wm.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.UPDATE, req)
        } else {
            wm.cancelUniqueWork(WORK_NAME)
        }
    }

    /** يعمل نسخة لو جه ميعادها. يرجع true لو اتعملت نسخة. */
    @Synchronized
    fun runIfDue(ctx: Context): Boolean {
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return false
        if (!schedule(p).isDue(Calendar.getInstance(), p.getLong("lastRun", 0L))) return false
        runNow(ctx)
        return true
    }

    /** يعمل نسخة دلوقتي. يرمي استثناء برسالة عربية لو فشل، ويسجّلها كآخر خطأ. */
    @Synchronized
    fun runNow(ctx: Context): String {
        val p = prefs(ctx)
        try {
            val name = backupTo(ctx, p)
            p.edit().putLong("lastRun", System.currentTimeMillis()).putString("lastFile", name).remove("lastError").commit()
            return name
        } catch (e: Exception) {
            p.edit().putString("lastError", e.message ?: "تعذر عمل النسخة").commit()
            throw e
        }
    }

    private fun backupTo(ctx: Context, p: SharedPreferences): String {
        val dbPath = p.getString("dbPath", null) ?: throw IllegalStateException("افتح التطبيق مرة الأول")
        val dbFile = File(dbPath)
        if (!dbFile.exists()) throw IllegalStateException("ملف البيانات مش موجود")
        if (p.getString("account", null) == null) throw IllegalStateException("اربط حساب جوجل الأول")

        val drive = DriveClient(silentToken(ctx))
        checkpoint(dbPath)
        val stamp = SimpleDateFormat("yyyy-MM-dd_HH-mm", Locale.US).format(System.currentTimeMillis())
        val name = "$FILE_PREFIX$stamp$FILE_EXT"
        try {
            val folder = drive.ensureFolder(p.getString("driveFolderId", null))
            p.edit().putString("driveFolderId", folder).commit()
            drive.upload(folder, name, dbFile)
            drive.prune(folder, p.getInt("keep", 10))
        } catch (e: DriveClient.HttpError) {
            throw IllegalStateException(
                if (e.code == 401 || e.code == 403) "جوجل رفض الرفع، اربط الحساب تاني" else "فشل الرفع على Drive (${e.code})",
            )
        } catch (e: java.io.IOException) {
            throw IllegalStateException("فشل الرفع على Drive، اتأكد من النت")
        }
        return name
    }

    /** يكتب أي تعديلات لسه في ملف WAL جوه الملف الأساسي قبل النسخ. */
    private fun checkpoint(dbPath: String) {
        if (!File("$dbPath-wal").exists()) return
        try {
            SQLiteDatabase.openDatabase(dbPath, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                db.rawQuery("PRAGMA wal_checkpoint(FULL)", null).use { it.moveToFirst() }
            }
        } catch (_: Exception) {
        }
    }
}
