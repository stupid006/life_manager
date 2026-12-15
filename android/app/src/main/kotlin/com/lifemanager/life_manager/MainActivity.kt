package com.lifemanager.life_manager

import android.os.Bundle
import android.os.Build
import android.Manifest
import android.provider.Settings
import android.net.Uri
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import android.app.Activity
import android.content.Intent
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.concurrent.thread

class MainActivity : FlutterFragmentActivity() {
    private var notificationPermission: MethodChannel.Result? = null
    private var pending: MethodChannel.Result? = null
    private var exportText: String? = null
    private val maxBytes = 10 * 1024 * 1024

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "life_manager/reminders")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "sync" -> result.success(ReminderScheduler.sync(this,
                            call.argument<List<Map<String, Any?>>>("entries") ?: emptyList()))
                        "requestPermission" -> {
                            if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(this,
                                    Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                if (notificationPermission != null) result.error("busy", "Permission pending", null)
                                else {
                                    notificationPermission = result
                                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 703)
                                }
                            } else result.success(ReminderScheduler.enabled(this))
                        }
                        "settings" -> {
                            val intent = if (Build.VERSION.SDK_INT >= 26)
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.parse("package:$packageName"))
                            startActivity(intent)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    notificationPermission = null
                    result.error("reminders", "Cannot update reminders", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "life_manager/backup")
            .setMethodCallHandler { call, result ->
                if (call.method != "save" && call.method != "pick") {
                    result.notImplemented()
                } else if (pending != null) {
                    result.error("busy", "A file operation is in progress", null)
                } else {
                    val text = call.argument<String>("text")
                    if (call.method == "save" && (text == null || text.toByteArray(Charsets.UTF_8).size > maxBytes)) {
                        result.error("size", "Backup is missing or too large", null)
                    } else {
                        pending = result
                        exportText = text
                        try {
                            val saving = call.method == "save"
                            val intent = Intent(if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .setType(if (saving) "application/json" else "*/*")
                            if (saving) intent.putExtra(Intent.EXTRA_TITLE, "LifeManager-${System.currentTimeMillis()}.json")
                            startActivityForResult(intent, if (saving) 701 else 702)
                        } catch (_: Exception) {
                            pending = null
                            exportText = null
                            result.error("picker", "Cannot open document picker", null)
                        }
                    }
                }
            }
    }

    @Deprecated("Legacy activity result bridge for Flutter channel")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 701 && requestCode != 702) return
        val result = pending ?: return
        val text = exportText
        val uri = data?.data
        pending = null
        exportText = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(if (requestCode == 701) false else null)
            return
        }
        thread {
            try {
                if (requestCode == 701) {
                    contentResolver.openOutputStream(uri, "wt")!!.use {
                        it.write(requireNotNull(text).toByteArray(Charsets.UTF_8))
                    }
                    runOnUiThread { result.success(true) }
                } else {
                    val bytes = ByteArrayOutputStream()
                    contentResolver.openInputStream(uri)!!.use { input ->
                        val buffer = ByteArray(8192)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            if (bytes.size() + count > maxBytes) throw IllegalArgumentException("File too large")
                            bytes.write(buffer, 0, count)
                        }
                    }
                    val decoded = Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes.toByteArray())).toString()
                    runOnUiThread { result.success(decoded) }
                }
            } catch (_: Exception) {
                runOnUiThread { result.error("file", "Cannot read or write backup", null) }
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 703) {
            notificationPermission?.success(ReminderScheduler.enabled(this))
            notificationPermission = null
        }
    }

    override fun onDestroy() {
        notificationPermission?.error("closed", "Activity closed", null)
        notificationPermission = null
        pending?.error("closed", "Activity closed", null)
        pending = null
        exportText = null
        super.onDestroy()
    }
}
