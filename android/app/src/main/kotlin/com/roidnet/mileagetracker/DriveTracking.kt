package com.roidnet.mileagetracker

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
import com.google.android.gms.location.ActivityTransitionResult
import com.google.android.gms.location.DetectedActivity
import org.json.JSONArray
import org.json.JSONObject

/** Activity-recognition registration and durable handoff to the Flutter log. */
object DriveTracking {

    private const val PREFS = "drive_tracking"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_PENDING = "pending_drives"
    private const val KEY_LAST_REJECTED = "last_rejected_fix_count"
    private const val KEY_LAST_ERROR = "last_recording_error"

    const val KEY_RECORDING_ID = "recording_id"
    const val KEY_RECORDING_START_AT = "recording_start_at"
    const val KEY_RECORDING_METRES = "recording_metres"
    const val KEY_RECORDING_REJECTED = "recording_rejected_fix_count"
    const val KEY_RECORDING_ERROR = "recording_error"
    const val KEY_LAST_LATITUDE = "recording_last_latitude"
    const val KEY_LAST_LONGITUDE = "recording_last_longitude"
    const val KEY_LAST_LOCATION_TIME = "recording_last_location_time"

    /** Completes only when Play services confirms the transition subscription. */
    fun enable(context: Context, onComplete: (Boolean) -> Unit) {
        prefs(context).edit().putBoolean(KEY_ENABLED, false).commit()
        val transitions = listOf(
            transition(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
            transition(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_EXIT),
        )
        val task = try {
            ActivityRecognition.getClient(context)
                .requestActivityTransitionUpdates(ActivityTransitionRequest(transitions), pendingIntent(context))
        } catch (_: SecurityException) {
            prefs(context).edit().putBoolean(KEY_ENABLED, false).commit()
            recordTrackingError(context, "activity_transition_permission_missing")
            onComplete(false)
            return
        } catch (_: Exception) {
            prefs(context).edit().putBoolean(KEY_ENABLED, false).commit()
            recordTrackingError(context, "activity_transition_registration_failed")
            onComplete(false)
            return
        }
        task.addOnSuccessListener {
            val saved = prefs(context).edit().putBoolean(KEY_ENABLED, true).commit()
            if (saved) {
                onComplete(true)
            } else {
                runCatching {
                    ActivityRecognition.getClient(context)
                        .removeActivityTransitionUpdates(pendingIntent(context))
                }
                recordTrackingError(context, "tracking_state_save_failed")
                onComplete(false)
            }
        }.addOnFailureListener {
            prefs(context).edit().putBoolean(KEY_ENABLED, false).commit()
            recordTrackingError(context, "activity_transition_registration_failed")
            onComplete(false)
        }
    }

    fun disable(context: Context) {
        if (!prefs(context).edit().putBoolean(KEY_ENABLED, false).commit()) {
            recordTrackingError(context, "tracking_state_save_failed")
        }
        try {
            ActivityRecognition.getClient(context)
                .removeActivityTransitionUpdates(pendingIntent(context))
                .addOnFailureListener {
                    recordTrackingError(context, "activity_transition_unregister_failed")
                }
        } catch (_: Exception) {
            recordTrackingError(context, "activity_transition_unregister_failed")
        }
        DriveRecordingService.stop(context)
    }

    private fun transition(activity: Int, type: Int) =
        ActivityTransition.Builder()
            .setActivityType(activity)
            .setActivityTransition(type)
            .build()

    private fun pendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, DriveTransitionReceiver::class.java)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_MUTABLE
        }
        return PendingIntent.getBroadcast(context, 0, intent, flags)
    }

    fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, false)

    /** Drives the phone recorded and the log has not taken yet. */
    fun pendingDrives(context: Context): List<Map<String, Any?>> {
        val raw = prefs(context).getString(KEY_PENDING, null) ?: return emptyList()
        val out = mutableListOf<Map<String, Any?>>()
        runCatching {
            val array = JSONArray(raw)
            for (i in 0 until array.length()) {
                val o = array.getJSONObject(i)
                out.add(
                    mapOf(
                        "id" to o.getString("id"),
                        "startAt" to o.getString("startAt"),
                        "endAt" to o.getString("endAt"),
                        "distanceKm" to o.getDouble("distanceKm"),
                        "rejectedFixCount" to o.optInt("rejectedFixCount", 0),
                        "error" to if (o.isNull("error")) null else o.optString("error"),
                    ),
                )
            }
        }
        return out
    }

    /** Persists a completed drive, including quality warnings, for Dart to take. */
    fun addDrive(
        context: Context,
        id: String,
        startAt: String,
        endAt: String,
        km: Double,
        rejectedFixCount: Int,
        error: String?,
    ) {
        val prefs = prefs(context)
        val array = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        array.put(
            JSONObject()
                .put("id", id)
                .put("startAt", startAt)
                .put("endAt", endAt)
                .put("distanceKm", km)
                .put("rejectedFixCount", rejectedFixCount)
                .put("error", error ?: JSONObject.NULL),
        )
        if (!prefs.edit()
                .putString(KEY_PENDING, array.toString())
                .putInt(KEY_LAST_REJECTED, rejectedFixCount)
                .putString(KEY_LAST_ERROR, error ?: "")
                .commit()
        ) {
            recordTrackingError(context, "pending_drive_save_failed")
        }
    }

    fun trackingStatus(context: Context): Map<String, Any> {
        val prefs = prefs(context)
        return mapOf(
            "rejectedFixCount" to prefs.getInt(KEY_LAST_REJECTED, 0),
            "error" to (prefs.getString(KEY_LAST_ERROR, "") ?: ""),
        )
    }

    fun clearTrackingStatus(context: Context) {
        prefs(context).edit()
            .putInt(KEY_LAST_REJECTED, 0)
            .putString(KEY_LAST_ERROR, "")
            .apply()
    }

    /** Persist a failure before the receiver returns to the system. */
    fun recordTrackingError(context: Context, message: String) {
        prefs(context).edit().putString(KEY_LAST_ERROR, message).commit()
    }

    fun clearDrives(context: Context, ids: List<String>) {
        if (ids.isEmpty()) return
        val prefs = prefs(context)
        val array = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        val kept = JSONArray()
        for (i in 0 until array.length()) {
            val o = array.getJSONObject(i)
            if (!ids.contains(o.getString("id"))) kept.put(o)
        }
        prefs.edit().putString(KEY_PENDING, kept.toString()).commit()
    }
}

/**
 * Receives only the two requested transitions. A drive starts a location
 * foreground service and leaving the vehicle stops it.
 */
class DriveTransitionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val enabled = DriveTracking.prefs(context).getBoolean("enabled", false)
        if (!enabled) return
        val transition = ActivityTransitionResult.extractResult(intent) ?: return
        for (event in transition.transitionEvents) {
            if (event.activityType != DetectedActivity.IN_VEHICLE) continue
            when (event.transitionType) {
                ActivityTransition.ACTIVITY_TRANSITION_ENTER ->
                    DriveRecordingService.start(context)
                ActivityTransition.ACTIVITY_TRANSITION_EXIT ->
                    DriveRecordingService.stop(context)
            }
        }
    }
}
