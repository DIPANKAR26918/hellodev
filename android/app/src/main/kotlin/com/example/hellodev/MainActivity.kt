package com.example.hellodev

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pushMethodChannel: MethodChannel? = null
    private var pendingNotificationTap: Map<String, String>? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureNotificationChannel()
        pushMethodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PUSH_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "showForegroundNotification" -> showForegroundNotification(call, result)
                    "getPendingNotificationTap" -> {
                        result.success(pendingNotificationTap)
                        pendingNotificationTap = null
                    }
                    "notificationTapHandled" -> {
                        pendingNotificationTap = null
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        mainHandler.post { dispatchNotificationTap() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        mainHandler.post { dispatchNotificationTap() }
    }

    private fun drawableToBitmap(resourceId: Int): Bitmap {
        val drawable = requireNotNull(getDrawable(resourceId))
        val width = drawable.intrinsicWidth.coerceAtLeast(1)
        val height = drawable.intrinsicHeight.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return bitmap
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                "HelloDev activity",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Messages, reactions and developer activity"
            }
        )
    }

    private fun showForegroundNotification(call: MethodCall, result: MethodChannel.Result) {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            result.success(false)
            return
        }

        val title = call.argument<String>("title")?.takeIf { it.isNotBlank() } ?: "HelloDev"
        val body = call.argument<String>("body")?.takeIf { it.isNotBlank() }
            ?: "You have a new update."
        val notificationId = call.argument<Int>("notificationId") ?: System.currentTimeMillis().toInt()
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        ensureNotificationChannel()

        val tapIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_NOTIFICATION_ID, call.argument<String>("notification_id") ?: "")
            putExtra(EXTRA_EVENT_TYPE, call.argument<String>("event_type") ?: "")
            putExtra(EXTRA_ENTITY_TYPE, call.argument<String>("entity_type") ?: "")
            putExtra(EXTRA_ENTITY_ID, call.argument<String>("entity_id") ?: "")
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            notificationId,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }
        notificationManager.notify(
            notificationId,
            builder
                .setSmallIcon(R.drawable.ic_stat_hellodev)
                .setLargeIcon(drawableToBitmap(R.drawable.hellodev_notification_large_icon))
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()
        )
        result.success(true)
    }

    private fun dispatchNotificationTap() {
        val currentIntent = intent ?: return
        val notificationId = currentIntent.getStringExtra(EXTRA_NOTIFICATION_ID) ?: return
        pendingNotificationTap = mapOf(
            "notification_id" to notificationId,
            "event_type" to (currentIntent.getStringExtra(EXTRA_EVENT_TYPE) ?: ""),
            "entity_type" to (currentIntent.getStringExtra(EXTRA_ENTITY_TYPE) ?: ""),
            "entity_id" to (currentIntent.getStringExtra(EXTRA_ENTITY_ID) ?: "")
        )
        pushMethodChannel?.invokeMethod("notificationTapped", pendingNotificationTap)
        currentIntent.removeExtra(EXTRA_NOTIFICATION_ID)
        currentIntent.removeExtra(EXTRA_EVENT_TYPE)
        currentIntent.removeExtra(EXTRA_ENTITY_TYPE)
        currentIntent.removeExtra(EXTRA_ENTITY_ID)
        // Dart retrieves this payload after installing the MethodChannel handler.
    }

    companion object {
        private const val PUSH_CHANNEL = "io.hellodev.app/push_notifications"
        private const val CHANNEL_ID = "hellodev_activity"
        private const val EXTRA_NOTIFICATION_ID = "notification_id"
        private const val EXTRA_EVENT_TYPE = "event_type"
        private const val EXTRA_ENTITY_TYPE = "entity_type"
        private const val EXTRA_ENTITY_ID = "entity_id"
    }
}
