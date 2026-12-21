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

/** Records a drive and keeps its in-flight state across service recreation. */
class DriveRecordingService : Service() {

    private var driveId: String? = null
    private var startAt: Instant? = null
    private var last: Location? = null
    private var metres = 0.0
    private var rejectedFixCount = 0
    private var locationError: String? = null

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            for (location in result.locations) {
                val previous = last
                if (previous != null) {
                    val step = previous.distanceTo(location)
                    val seconds = (location.time - previous.time) / 1000.0
                    if (seconds > 0 && step / seconds < MAX_SPEED_METRES_PER_SECOND) {
                        metres += step
                    } else {
                        rejectedFixCount++
                    }
                }
                last = location
                persistRecordingState()
            }
            if (rejectedFixCount > 0 || locationError != null) updateNotification()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            finish()
            return START_NOT_STICKY
        }
        if (startAt == null) {
            restoreOrBegin()
            startForeground(NOTIFICATION_ID, notification())
            requestUpdates()
        }
        return START_STICKY
    }

    private fun restoreOrBegin() {
        val prefs = DriveTracking.prefs(this)
        val savedStart = prefs.getString(DriveTracking.KEY_RECORDING_START_AT, null)
        val restoredStart = savedStart?.let { runCatching { Instant.parse(it) }.getOrNull() }
        if (restoredStart != null) {
            startAt = restoredStart
            driveId = prefs.getString(DriveTracking.KEY_RECORDING_ID, null) ?: UUID.randomUUID().toString()
            metres = prefs.getString(DriveTracking.KEY_RECORDING_METRES, "0")?.toDoubleOrNull() ?: 0.0
            rejectedFixCount = prefs.getInt(DriveTracking.KEY_RECORDING_REJECTED, 0)
            locationError = prefs.getString(DriveTracking.KEY_RECORDING_ERROR, null)
            val latitude = prefs.getString(DriveTracking.KEY_LAST_LATITUDE, null)?.toDoubleOrNull()
            val longitude = prefs.getString(DriveTracking.KEY_LAST_LONGITUDE, null)?.toDoubleOrNull()
            val time = prefs.getLong(DriveTracking.KEY_LAST_LOCATION_TIME, 0L)
            if (latitude != null && longitude != null && time > 0L) {
                last = Location("restored").apply {
                    this.latitude = latitude
                    this.longitude = longitude
                    this.time = time
                }
            }
            persistRecordingState()
            return
        }
        if (savedStart != null) {
            DriveTracking.recordTrackingError(this, "recording_state_unreadable")
        }
        driveId = UUID.randomUUID().toString()
        startAt = Instant.now()
        last = null
        metres = 0.0
        rejectedFixCount = 0
        locationError = null
        persistRecordingState()
    }

    private fun persistRecordingState() {
        val editor = DriveTracking.prefs(this).edit()
            .putString(DriveTracking.KEY_RECORDING_ID, driveId)
            .putString(DriveTracking.KEY_RECORDING_START_AT, startAt?.toString())
            .putString(DriveTracking.KEY_RECORDING_METRES, metres.toString())
            .putInt(DriveTracking.KEY_RECORDING_REJECTED, rejectedFixCount)
            .putString(DriveTracking.KEY_RECORDING_ERROR, locationError)
        val location = last
        if (location == null) {
            editor.remove(DriveTracking.KEY_LAST_LATITUDE)
                .remove(DriveTracking.KEY_LAST_LONGITUDE)
                .remove(DriveTracking.KEY_LAST_LOCATION_TIME)
        } else {
            editor.putString(DriveTracking.KEY_LAST_LATITUDE, location.latitude.toString())
                .putString(DriveTracking.KEY_LAST_LONGITUDE, location.longitude.toString())
                .putLong(DriveTracking.KEY_LAST_LOCATION_TIME, location.time)
        }
        if (!editor.commit()) {
            locationError = "recording_state_save_failed"
            DriveTracking.recordTrackingError(this, locationError!!)
        }
    }

    private fun clearRecordingState() {
        DriveTracking.prefs(this).edit()
            .remove(DriveTracking.KEY_RECORDING_ID)
            .remove(DriveTracking.KEY_RECORDING_START_AT)
            .remove(DriveTracking.KEY_RECORDING_METRES)
            .remove(DriveTracking.KEY_RECORDING_REJECTED)
            .remove(DriveTracking.KEY_RECORDING_ERROR)
            .remove(DriveTracking.KEY_LAST_LATITUDE)
            .remove(DriveTracking.KEY_LAST_LONGITUDE)
            .remove(DriveTracking.KEY_LAST_LOCATION_TIME)
            .commit()
    }

    private fun requestUpdates() {
        val request = LocationRequest.Builder(
            Priority.PRIORITY_BALANCED_POWER_ACCURACY,
            INTERVAL_MS,
        )
            .setMinUpdateDistanceMeters(MIN_UPDATE_DISTANCE_METRES)
            .setWaitForAccurateLocation(false)
            .build()
        try {
            LocationServices.getFusedLocationProviderClient(this)
                .requestLocationUpdates(request, callback, mainLooper)
                .addOnFailureListener {
                    locationError = "location_updates_failed"
                    DriveTracking.recordTrackingError(this, locationError!!)
                    persistRecordingState()
                    updateNotification()
                }
        } catch (_: SecurityException) {
            locationError = "location_permission_missing"
            DriveTracking.recordTrackingError(this, locationError!!)
            persistRecordingState()
            updateNotification()
        } catch (_: Exception) {
            locationError = "location_updates_failed"
            DriveTracking.recordTrackingError(this, locationError!!)
            persistRecordingState()
            updateNotification()
        }
    }

    /** Ends the drive and hands its complete measurement and warnings to Dart. */
    private fun finish() {
        runCatching {
            LocationServices.getFusedLocationProviderClient(this)
                .removeLocationUpdates(callback)
        }.onFailure {
            locationError = locationError ?: "location_updates_stop_failed"
        }
        val start = startAt
        if (start != null) {
            if (metres <= 0.0 && locationError == null) {
                locationError = "no_location_fixes"
            }
            DriveTracking.addDrive(
                this,
                driveId ?: UUID.randomUUID().toString(),
                start.toString(),
                Instant.now().toString(),
                metres / 1000.0,
                rejectedFixCount,
                locationError,
            )
        }
        startAt = null
        driveId = null
        last = null
        metres = 0.0
        rejectedFixCount = 0
        locationError = null
        clearRecordingState()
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
        val body = when {
            locationError != null -> getString(R.string.drive_notification_location_error)
            rejectedFixCount > 0 -> getString(R.string.drive_notification_rejected_fixes, rejectedFixCount)
            else -> getString(R.string.drive_notification_body)
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(getString(R.string.drive_notification_title))
            .setContentText(body)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(0, getString(R.string.drive_notification_stop), stop)
            .build()
    }

    private fun updateNotification() {
        if (startAt == null) return
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification())
    }

    override fun onDestroy() {
        runCatching {
            LocationServices.getFusedLocationProviderClient(this)
                .removeLocationUpdates(callback)
        }
        // Do not clear persisted state here. Android can recreate a START_STICKY
        // service after process death, and the next instance resumes this drive.
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_ID = "drive_recording"
        private const val NOTIFICATION_ID = 4212
        private const val INTERVAL_MS = 20_000L
        private const val MIN_UPDATE_DISTANCE_METRES = 25f
        private const val MAX_SPEED_METRES_PER_SECOND = 70.0
        private const val ACTION_STOP = "com.roidnet.mileagetracker.STOP_RECORDING"

        fun start(context: Context) {
            try {
                val intent = Intent(context, DriveRecordingService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                DriveTracking.recordTrackingError(context, "foreground_service_start_failed")
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, DriveRecordingService::class.java)
                .setAction(ACTION_STOP)
            try {
                context.startService(intent)
            } catch (_: Exception) {
                DriveTracking.recordTrackingError(context, "foreground_service_stop_failed")
            }
        }
    }
}
