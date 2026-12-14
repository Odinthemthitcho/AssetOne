
package com.example.assetone

import android.app.Activity
import android.content.Intent
import java.security.MessageDigest
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingCsv: Pair<MethodChannel.Result, String>? = null
    private var pendingDocument: MethodChannel.Result? = null
    private var maxBytes = 0L
    private val documentTypes = arrayOf("application/pdf", "image/jpeg", "image/png")
    private var pendingEvidence: MethodChannel.Result? = null
    private val CHANNEL = "vn.assetone.assetone/storage"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.assetone.assetone/documents")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveCsv" -> {
                        val csv = call.arguments as? String
                        if (csv == null || pendingCsv != null) {
                            result.error("BUSY", "Không thể xuất vào lúc này.", null)
                        } else try {
                            pendingCsv = Pair(result, csv)
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "text/csv"
                                putExtra(Intent.EXTRA_TITLE, "AssetOne-giao-dich.csv")
                            }
                            startActivityForResult(intent, 9125)
                        } catch (_: Exception) {
                            pendingCsv = null
                            result.error("SAVE", "Không chọn được nơi lưu.", null)
                        }
                    }
                    "pick" -> {
                        if (pendingDocument != null || pendingEvidence != null) {
                            result.error("BUSY", "Đang chọn tệp.", null)
                        } else {
                            maxBytes = (call.arguments as? Number)?.toLong()?.coerceIn(1L, 25L * 1024 * 1024) ?: 10485760L
                            pendingDocument = result
                            try {
                                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "*/*"
                                    putExtra(Intent.EXTRA_MIME_TYPES, documentTypes)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                                }
                                startActivityForResult(intent, 9124)
                            } catch (_: Exception) {
                                pendingDocument = null
                                result.error("PICKER", "Không mở được trình chọn tệp.", null)
                            }
                        }
                    }
                    "open" -> try {
                        val uri = Uri.parse(call.arguments as? String ?: "")
                        require(uri.scheme == "content" && contentResolver.persistedUriPermissions.any {
                            it.uri == uri && it.isReadPermission
                        })
                        val mime = contentResolver.getType(uri)
                        require(mime != null && mime in documentTypes)
                        startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mime)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("OPEN", "Không thể mở. Kiểm tra tệp gốc và ứng dụng đọc tệp.", null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "directory" -> {
                    // App-private storage directory on Android.
                    result.success(filesDir.absolutePath)
                }

                "pickEvidence" -> {
                    if (pendingEvidence != null) {
                        result.error("BUSY", "Another picker is open", null)
                    } else {
                        pendingEvidence = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/jpeg", "image/png"))
                            }
                            startActivityForResult(intent, 9123)
                        } catch (e: Exception) {
                            pendingEvidence = null
                            result.error("PICKER", "Cannot open document picker", null)
                        }
                    }
                }

                "openAuthorization" -> {
                    val uri = Uri.parse(call.arguments as? String ?: "")
                    if (uri.scheme != "https" || uri.host != "my.sepay.vn") {
                        result.error("INVALID_URL", "Invalid authorization URL", null)
                    } else {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("BROWSER", "Cannot open browser", null)
                        }
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    @Deprecated("Android activity result API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 9125) {
            val (reply, text) = pendingCsv ?: return
            pendingCsv = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                reply.success(false)
                return
            }
            Thread {
                try {
                    require(uri.scheme == "content")
                    contentResolver.openOutputStream(uri)?.use {
                        it.write(text.toByteArray(Charsets.UTF_8))
                    } ?: error("No output")
                    runOnUiThread { reply.success(true) }
                } catch (_: Exception) {
                    runOnUiThread { reply.error("SAVE", "Không ghi được tệp.", null) }
                }
            }.start()
            return
        }
        if (requestCode == 9124) {
            val reply = pendingDocument ?: return
            val limit = maxBytes
            pendingDocument = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                reply.success(null)
                return
            }
            Thread {
                try {
                    require(uri.scheme == "content")
                    val mime = contentResolver.getType(uri)
                    require(mime != null && mime in documentTypes)
                    var total = 0L
                    contentResolver.openInputStream(uri)?.use { stream ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            val read = stream.read(buffer)
                            if (read < 0) break
                            total += read
                            require(total <= limit)
                        }
                    }
                    require(total > 0)
                    val column = android.provider.OpenableColumns.DISPLAY_NAME
                    val name = contentResolver.query(uri, arrayOf(column), null, null, null)?.use {
                        if (it.moveToFirst()) it.getString(0) else null
                    } ?: "Chứng từ"
                    contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    runOnUiThread { reply.success(mapOf("name" to name, "uri" to uri.toString())) }
                } catch (_: Exception) {
                    runOnUiThread { reply.error("DOCUMENT", "Không đọc được tệp. Kiểm tra quyền truy cập, dung lượng và định dạng.", null) }
                }
            }.start()
            return
        }
        if (requestCode != 9123) return
        val result = pendingEvidence ?: return
        pendingEvidence = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        Thread {
            try {
                val mime = contentResolver.getType(uri)
                require(mime in listOf("application/pdf", "image/jpeg", "image/png"))
                val digest = MessageDigest.getInstance("SHA-256")
                var total = 0L
                contentResolver.openInputStream(uri)?.use { input ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        require(total <= 10L * 1024 * 1024)
                        digest.update(buffer, 0, count)
                    }
                } ?: error("Cannot read document")
                require(total > 0)
                val hex = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
                runOnUiThread { result.success(hex) }
            } catch (e: Exception) {
                runOnUiThread { result.error("DOCUMENT", "Chỉ hỗ trợ PDF/JPG/PNG tối đa 10 MB", null) }
            }
        }.start()
    }
}
