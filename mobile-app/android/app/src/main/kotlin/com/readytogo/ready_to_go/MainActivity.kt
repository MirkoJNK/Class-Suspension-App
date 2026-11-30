package com.readytogo.ready_to_go

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannels(listOf(
                NotificationChannel("class_updates", "Class updates", NotificationManager.IMPORTANCE_DEFAULT),
                NotificationChannel("emergency_alerts", "Emergency alerts", NotificationManager.IMPORTANCE_HIGH)
            ))
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ready_to_go/push")
            .setMethodCallHandler { call, result ->
                if (call.method != "showNotification") {
                    result.notImplemented()
                } else {
                    val title = call.argument<String>("title").orEmpty()
                    val body = call.argument<String>("body").orEmpty()
                    val id = call.argument<String>("id").orEmpty()
                    if (title.isNotBlank() || body.isNotBlank()) {
                        showNotification(manager, id, title, body, call.argument<Boolean>("emergency") == true)
                    }
                    result.success(null)
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun showNotification(manager: NotificationManager, id: String, title: String, body: String, emergency: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        if (!manager.areNotificationsEnabled()) return

        val channel = if (emergency) "emergency_alerts" else "class_updates"
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channel)
        } else {
            Notification.Builder(this).setPriority(if (emergency) Notification.PRIORITY_HIGH else Notification.PRIORITY_DEFAULT)
        }
        val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val openApp = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        manager.notify(id.hashCode(), builder
            .setSmallIcon(R.drawable.ic_push_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(openApp)
            .setAutoCancel(true)
            .build())
    }
}
