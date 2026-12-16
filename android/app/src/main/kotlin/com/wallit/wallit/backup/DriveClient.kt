package com.wallit.wallit.backup

import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/**
 * أقل جزء محتاجينه من Google Drive API v3 بصلاحية drive.file:
 * التطبيق يشوف ويعدّل الملفات اللي هو عملها بس، مش باقي الـ Drive.
 */
class DriveClient(private val token: String) {
    class HttpError(val code: Int, body: String) : Exception("Drive $code: $body")

    private fun request(method: String, url: String, contentType: String? = null, body: ByteArray? = null): String {
        val c = URL(url).openConnection() as HttpURLConnection
        c.requestMethod = method
        c.connectTimeout = 30_000
        c.readTimeout = 120_000
        c.setRequestProperty("Authorization", "Bearer $token")
        if (body != null) {
            c.doOutput = true
            c.setRequestProperty("Content-Type", contentType)
            c.setFixedLengthStreamingMode(body.size)
            c.outputStream.use { it.write(body) }
        }
        val code = c.responseCode
        val text = (if (code < 400) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() } ?: ""
        c.disconnect()
        if (code >= 400) throw HttpError(code, text.take(300))
        return text
    }

    private fun q(s: String) = URLEncoder.encode(s, "UTF-8")

    fun email(): String? = try {
        JSONObject(request("GET", "$API/about?fields=user(emailAddress)")).getJSONObject("user").optString("emailAddress")
    } catch (_: Exception) {
        null
    }

    /** يرجّع الفولدر لو لسه موجود ومش في سلة المهملات، وإلا يعمل واحد جديد. */
    fun ensureFolder(knownId: String?): String {
        if (knownId != null) {
            try {
                val f = JSONObject(request("GET", "$API/files/$knownId?fields=id,trashed"))
                if (!f.optBoolean("trashed")) return knownId
            } catch (e: HttpError) {
                if (e.code != 404) throw e
            }
        }
        val meta = JSONObject().put("name", FOLDER_NAME).put("mimeType", FOLDER_MIME)
        return JSONObject(request("POST", "$API/files?fields=id", "application/json", meta.toString().toByteArray()))
            .getString("id")
    }

    fun upload(folderId: String, name: String, file: File): String {
        val boundary = "wallit${System.nanoTime()}"
        val meta = JSONObject().put("name", name).put("parents", org.json.JSONArray().put(folderId))
        val body = ByteArrayOutputStream().apply {
            write("--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n".toByteArray())
            write("--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n".toByteArray())
            write(file.readBytes())
            write("\r\n--$boundary--\r\n".toByteArray())
        }.toByteArray()
        return JSONObject(
            request("POST", "$UPLOAD/files?uploadType=multipart&fields=id", "multipart/related; boundary=$boundary", body),
        ).getString("id")
    }

    /** يمسح النسخ التلقائية القديمة ويسيب آخر [keep] نسخة (0 = يسيب الكل). */
    fun prune(folderId: String, keep: Int) {
        if (keep <= 0) return
        val query = "'$folderId' in parents and name contains '${AutoBackup.FILE_PREFIX}' and trashed = false"
        val res = JSONObject(request("GET", "$API/files?q=${q(query)}&orderBy=name%20desc&pageSize=200&fields=files(id,name)"))
        val files = res.getJSONArray("files")
        for (i in keep until files.length()) {
            try {
                request("DELETE", "$API/files/${files.getJSONObject(i).getString("id")}")
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        const val SCOPE = "https://www.googleapis.com/auth/drive.file"
        const val FOLDER_NAME = "WaLLIt Backups"
        private const val FOLDER_MIME = "application/vnd.google-apps.folder"
        private const val API = "https://www.googleapis.com/drive/v3"
        private const val UPLOAD = "https://www.googleapis.com/upload/drive/v3"
    }
}
