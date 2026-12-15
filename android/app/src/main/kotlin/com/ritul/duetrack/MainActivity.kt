package com.ritul.duetrack

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity is required for the fingerprint / face unlock prompt.
class MainActivity : FlutterFragmentActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private var channel: MethodChannel? = null

    /** A bank SMS notification that was tapped, waiting for Flutter to take it. */
    private var pendingSms: Map<String, Any>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingSms = smsFrom(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val sms = smsFrom(intent) ?: return
        val ch = channel
        if (ch == null) pendingSms = sms else ch.invokeMethod("smsTapped", sms)
    }

    private fun smsFrom(i: Intent?): Map<String, Any>? {
        if (i?.action != SMS_ACTION) return null
        // "Save as Food" doesn't close the notification by itself.
        val nid = i.getIntExtra("nid", 0)
        if (nid != 0) androidx.core.app.NotificationManagerCompat.from(this).cancel(nid)
        return mapOf(
            "save" to i.getBooleanExtra("save", false),
            "address" to (i.getStringExtra("address") ?: ""),
            "body" to (i.getStringExtra("body") ?: ""),
            "date" to i.getLongExtra("date", System.currentTimeMillis()),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Reads bank SMS from the inbox, only on request, only on this phone.
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "duetrack/sms")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(granted())
                "hasAlerts" -> result.success(receiveGranted())
                "takePendingSms" -> {
                    result.success(pendingSms)
                    pendingSms = null
                }
                "requestPermission" -> {
                    if (granted() && receiveGranted()) {
                        result.success(true)
                    } else {
                        permissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS),
                            SMS_REQUEST
                        )
                    }
                }
                "inbox" -> {
                    if (!granted()) {
                        result.success(emptyList<Map<String, Any>>())
                    } else {
                        val since = (call.argument<Number>("since") ?: 0).toLong()
                        result.success(readInbox(since))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun granted() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    private fun receiveGranted() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

    private fun readInbox(since: Long): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("address", "body", "date"),
            "date > ?",
            arrayOf(since.toString()),
            "date DESC LIMIT 300"
        )?.use { c ->
            while (c.moveToNext()) {
                out.add(mapOf(
                    "address" to (c.getString(0) ?: ""),
                    "body" to (c.getString(1) ?: ""),
                    "date" to c.getLong(2),
                ))
            }
        }
        return out
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_REQUEST) {
            // Reading the inbox is what matters; alerts are a bonus.
            permissionResult?.success(granted())
            permissionResult = null
        }
    }

    companion object {
        private const val SMS_REQUEST = 4711
        const val SMS_ACTION = "com.ritul.duetrack.SMS_PAYMENT"
    }
}
