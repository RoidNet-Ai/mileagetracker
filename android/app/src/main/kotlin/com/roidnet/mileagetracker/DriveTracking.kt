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

/**
 * Drive detection, the cheap half of automatic tracking.
 *
 * The phone's activity recognition service already watches for a change of
 * activity, on the device, for every app that asks: it is a detection cost,
 * not a tracking cost. This app asks it for two transitions only - into a
 * vehicle and out of one - and starts recording when a drive begins. Between
 * drives there is no location request at all, which is the difference between
 * a few percent of battery on a day of driving and a few percent on every day.
 *
 * Activity recognition rather than a low-power location request is the route
 * chosen here because it is the only one that costs nothing when the person is
 * not driving, and it is already installed on the phone. The trade-off is
 * stated on the switch itself.
 */
object DriveTracking {

    private const val PREFS = "drive_tracking"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_PENDING = "pending_drives"

    fun enable(context: Context): Boolean {
        val transitions = listOf(
            transition(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER),
            transition(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_EXIT),
        )
        return try {
            val request = ActivityTransitionRequest(transitions)
            ActivityRecognition.getClient(context)
                .requestActivityTransitionUpdates(request, pendingIntent(context))
            prefs(context).edit().putBoolean(KEY_ENABLED, true).apply()
            true
        } catch (_: SecurityException) {
            // The permission was not actually granted: say so rather than
            // leaving a switch on over nothing.
            false
        } catch (_: Exception) {
            false
        }
    }

    fun disable(context: Context) {
        runCatching {
            ActivityRecognition.getClient(context)
                .removeActivityTransitionUpdates(pendingIntent(context))
        }
        prefs(context).edit().putBoolean(KEY_ENABLED, false).apply()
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

    /** The drives the phone recorded and the log has not taken yet. */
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
                    ),
                )
            }
        }
        return out
    }

    /** Writes one recorded drive for the app to take on its next open. */
    fun addDrive(context: Context, id: String, startAt: String, endAt: String, km: Double) {
        val array = JSONArray(prefs(context).getString(KEY_PENDING, "[]"))
        array.put(
            JSONObject()
                .put("id", id)
                .put("startAt", startAt)
                .put("endAt", endAt)
                .put("distanceKm", km),
        )
        prefs(context).edit().putString(KEY_PENDING, array.toString()).apply()
    }

    fun clearDrives(context: Context, ids: List<String>) {
        if (ids.isEmpty()) return
        val array = JSONArray(prefs(context).getString(KEY_PENDING, "[]"))
        val kept = JSONArray()
        for (i in 0 until array.length()) {
            val o = array.getJSONObject(i)
            if (!ids.contains(o.getString("id"))) kept.put(o)
        }
        prefs(context).edit().putString(KEY_PENDING, kept.toString()).apply()
    }
}

/**
 * The transition itself. Entering a vehicle starts the recording service;
 * leaving it stops the service, which writes the drive into the list above.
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
