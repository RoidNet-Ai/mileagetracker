package com.roidnet.mileagetracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.location.Location
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.time.Instant
import java.util.UUID

/**
 * Records one drive, and says so on the phone while it does.
 *
 * A foreground service with a notification, because a trip that stops
 * recording when the app is closed is worse than no automatic tracking at all:
 * the person would trust a log that quietly has a hole in it. The notification
 * is the price of the record and also the way to stop it.
 *
 * The location request is balanced accuracy at 20 seconds and 25 metres. That
 * is enough to measure a drive to a few metres over a journey, and it is
 * switched off the moment the phone says the person has left the vehicle.
 */
class DriveRecordingService : Service() {

    private var startAt: Instant? = null
    private var last: Location? = null
    private var metres = 0.0

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            for (location in result.locations) {
                val previous = last
                if (previous != null) {
                    val step = previous.distanceTo(location)
                    // A jump no car could make in the time between two fixes is
                    // a bad fix, not a drive: counting it would put invented
                    // kilometres in a tax log.
                    val seconds = (location.time - previous.time) / 1000.0
                    val plausible = seconds <= 0 || step / seconds < 70.0
                    if (plausible) metres += step
                }
                last = location
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            finish()
            return START_NOT_STICKY
        }
        if (startAt == null) {
            startAt = Instant.now()
            startForeground(NOTIFICATION_ID, notification())
            requestUpdates()
        }
        return START_STICKY
    }

    private fun requestUpdates() {
        val request = LocationRequest.Builder(
            Priority.PRIORITY_BALANCED_POWER_ACCURACY,
            INTERVAL_MS,
        )
            .setMinUpdateDistanceMeters(25f)
            .setWaitForAccurateLocation(false)
            .build()
        runCatching {
            LocationServices.getFusedLocationProviderClient(this)
                .requestLocationUpdates(request, callback, mainLooper)
        }
    }

    /** Ends the drive and hands it to the app's list of recorded drives. */
    private fun finish() {
        runCatching {
            LocationServices.getFusedLocationProviderClient(this)
                .removeLocationUpdates(callback)
        }
        val start = startAt
        val km = metres / 1000.0
        if (start != null && km > 0.0) {
            DriveTracking.addDrive(
                this,
                UUID.randomUUID().toString(),
                start.toString(),
                Instant.now().toString(),
                km,
            )
        }
        startAt = null
        last = null
        metres = 0.0
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notification(): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    getString(R.string.drive_channel_name),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, DriveRecordingService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(getString(R.string.drive_notification_title))
            .setContentText(getString(R.string.drive_notification_body))
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(0, getString(R.string.drive_notification_stop), stop)
            .build()
    }

    override fun onDestroy() {
        runCatching {
            LocationServices.getFusedLocationProviderClient(this)
                .removeLocationUpdates(callback)
        }
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_ID = "drive_recording"
        private const val NOTIFICATION_ID = 4212
        private const val INTERVAL_MS = 20_000L
        private const val ACTION_STOP = "com.roidnet.mileagetracker.STOP_RECORDING"

        fun start(context: Context) {
            val intent = Intent(context, DriveRecordingService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, DriveRecordingService::class.java)
                .setAction(ACTION_STOP)
            runCatching { context.startService(intent) }
        }
    }
}
