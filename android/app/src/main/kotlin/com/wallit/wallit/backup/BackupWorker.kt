package com.wallit.wallit.backup

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/** فحص دوري في الخلفية: لو جه ميعاد النسخة يعملها. */
class BackupWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        try {
            AutoBackup.runIfDue(applicationContext)
        } catch (_: Exception) {
            // الخطأ اتسجّل ويظهر في الشاشة، والمحاولة الجاية في الفحص اللي بعده.
        }
        return Result.success()
    }
}
