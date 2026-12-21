package com.roidnet.mileagetracker

import android.Manifest
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The bridge between the log and the phone's own drive detection.
 *
 * The switch completes only after the permissions are present and Google Play
 * services confirms that the activity-transition request was registered.
 */
class MainActivity : FlutterActivity() {

    private var pendingResult: MethodChannel.Result? = null
    private var waitingForBackgroundLocation = false
    private var hadExistingRegistration = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(isSupported())
                "isTrackingEnabled" -> result.success(DriveTracking.isEnabled(this))
                "enable" -> beginEnable(result)
                "disable" -> {
                    DriveTracking.disable(this)
                    result.success(null)
                }
                "pendingDrives" -> result.success(DriveTracking.pendingDrives(this))
                "clearDrives" -> {
                    val ids = call.argument<List<String>>("ids").orEmpty()
                    DriveTracking.clearDrives(this, ids)
                    result.success(null)
                }
                "trackingStatus" -> result.success(DriveTracking.trackingStatus(this))
                "clearTrackingStatus" -> {
                    DriveTracking.clearTrackingStatus(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (!waitingForBackgroundLocation) return
        waitingForBackgroundLocation = false
        if (hasBackgroundLocation()) {
            registerTransitions()
        } else {
            completeEnable(false)
        }
    }

    /** Whether this phone has Google Play services for activity transitions. */
    private fun isSupported(): Boolean =
        GoogleApiAvailability.getInstance()
            .isGooglePlayServicesAvailable(this) == ConnectionResult.SUCCESS

    private fun beginEnable(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("enable_in_progress", "Automatic tracking setup is already in progress", null)
            return
        }
        pendingResult = result
        hadExistingRegistration = DriveTracking.isEnabled(this)
        val missingBase = basePermissions().any { !isGranted(it) }
        val missingBackground = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            !hasBackgroundLocation()
        if (!missingBase && !missingBackground) {
            continueEnable()
            return
        }
        AlertDialog.Builder(this)
            .setTitle(R.string.drive_tracking_permission_title)
            .setMessage(R.string.drive_tracking_permission_message)
            .setPositiveButton(R.string.drive_tracking_continue) { _, _ -> requestBasePermissions() }
            .setNegativeButton(android.R.string.cancel) { _, _ -> completeEnable(false) }
            .setOnCancelListener { completeEnable(false) }
            .show()
    }

    /**
     * Android 10 can grant background location in this request. Android 11+
     * ignores a simultaneous background request, so that grant is handled
     * later through Settings after a separate explanation.
     */
    private fun requestBasePermissions() {
        val needed = basePermissions().filterNot(::isGranted).toMutableList()
        if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q && !hasBackgroundLocation()) {
            needed.add(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        }
        if (needed.isEmpty()) {
            continueEnable()
            return
        }
        ActivityCompat.requestPermissions(this, needed.toTypedArray(), REQUEST_DRIVE)
    }

    private fun basePermissions(): List<String> {
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            needed.add(Manifest.permission.ACTIVITY_RECOGNITION)
        }
        needed.add(Manifest.permission.ACCESS_FINE_LOCATION)
        needed.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            needed.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        return needed
    }

    private fun isGranted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun hasBasePermissions(): Boolean = basePermissions().all(::isGranted)

    private fun hasBackgroundLocation(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            isGranted(Manifest.permission.ACCESS_BACKGROUND_LOCATION)

    private fun continueEnable() {
        if (!hasBasePermissions()) {
            completeEnable(false)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !hasBackgroundLocation()) {
            showBackgroundLocationRationale()
            return
        }
        if (!hasBackgroundLocation()) {
            completeEnable(false)
            return
        }
        registerTransitions()
    }

    private fun showBackgroundLocationRationale() {
        AlertDialog.Builder(this)
            .setTitle(R.string.drive_background_permission_title)
            .setMessage(R.string.drive_background_permission_message)
            .setPositiveButton(R.string.drive_open_settings) { _, _ -> openBackgroundLocationSettings() }
            .setNegativeButton(android.R.string.cancel) { _, _ -> completeEnable(false) }
            .setOnCancelListener { completeEnable(false) }
            .show()
    }

    private fun openBackgroundLocationSettings() {
        waitingForBackgroundLocation = true
        try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null),
                ),
            )
        } catch (_: Exception) {
            waitingForBackgroundLocation = false
            completeEnable(false)
        }
    }

    private fun registerTransitions() {
        DriveTracking.enable(this) { enabled ->
            runOnUiThread { completeEnable(enabled) }
        }
    }

    private fun completeEnable(enabled: Boolean) {
        val result = pendingResult ?: return
        pendingResult = null
        waitingForBackgroundLocation = false
        if (!enabled && hadExistingRegistration) DriveTracking.disable(this)
        hadExistingRegistration = false
        result.success(enabled)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_DRIVE) return
        continueEnable()
    }

    companion object {
        private const val CHANNEL = "com.roidnet.mileagetracker/tracking"
        private const val REQUEST_DRIVE = 4211
    }
}
