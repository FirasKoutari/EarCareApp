package com.example.ear_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Foreground Service for background audio processing.
 * 
 * Keeps the app's audio engine alive even when:
 * - Screen is off
 * - User switches to another app
 * - OS attempts to kill background processes
 * 
 * Android requires a persistent notification while foreground service is running.
 */
class AudioForegroundService : Service() {
    companion object {
        private const val NOTIFICATION_ID = 1001
        private const val CHANNEL_ID = "ear_app_audio_channel"
        
        fun startAudioService(context: Context) {
            val intent = Intent(context, AudioForegroundService::class.java)
            intent.action = "com.example.ear_app.START_AUDIO"
            
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
        
        fun stopAudioService(context: Context) {
            val intent = Intent(context, AudioForegroundService::class.java)
            context.stopService(intent)
        }
    }

    private var isAudioRunning = false

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "com.example.ear_app.START_AUDIO" -> {
                startAudioForeground()
            }
            "com.example.ear_app.STOP_AUDIO" -> {
                stopAudioForeground()
            }
        }
        
        // Return START_STICKY to restart service if killed by OS
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        stopAudioForeground()
        super.onDestroy()
    }

    private fun startAudioForeground() {
        if (isAudioRunning) return

        isAudioRunning = true
        val notification = buildNotification()
        
        // Start foreground service with notification
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun stopAudioForeground() {
        if (!isAudioRunning) return

        isAudioRunning = false
        
        // Remove foreground notification
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun buildNotification(): Notification {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        // Create intent to open app when notification is tapped
        val intent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Ear Aid Active")
            .setContentText("Sound amplification is running")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentIntent(pendingIntent)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)  // Prevents user from dismissing notification
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val channel = NotificationChannel(
            CHANNEL_ID,
            "Ear Aid Audio",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Notifications for sound amplification service"
            setShowBadge(false)
        }

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(channel)
    }
}
