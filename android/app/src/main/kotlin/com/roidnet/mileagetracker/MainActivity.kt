package com.roidnet.mileagetracker

import android.Manifest
import android.app.Activity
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
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin

/**
 * The bridge between the log and the phone's own drive detection.
 *
 * Nothing here runs until the person turns the switch on in Settings: the
 * permissions are asked for at that moment, not at install, and the phone
 * records nothing before then.
 */
class MainActivity : FlutterActivity() {

    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        flutterEngine.plugins.add(GoogleMobileAdsPlugin())
        super.configureFlutterEngine(flutterEngine)
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine, "listTile", ListTileNativeAdFactory(this)
        )
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(isSupported())
                "enable" -> enable(result)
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
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Whether this phone can recognise a drive at all. Activity recognition is
     * part of Google Play services; a phone without it gets an honest "no"
     * rather than a switch that records nothing.
     */
    private fun isSupported(): Boolean =
        GoogleApiAvailability.getInstance()
            .isGooglePlayServicesAvailable(this) == ConnectionResult.SUCCESS

    /**
     * Asks for exactly what a background drive needs, then registers the
     * transition. The result is answered from the permission callback, because
     * a "yes" before the person has answered would turn the switch on over a
     * permission that was never granted.
     */
    private fun enable(result: MethodChannel.Result) {
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            needed.add(Manifest.permission.ACTIVITY_RECOGNITION)
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            needed.add(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            needed.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        }
        if (needed.isNotEmpty()) {
            pendingResult = result
            ActivityCompat.requestPermissions(this, needed.toTypedArray(), REQUEST_DRIVE)
            return
        }
        result.success(startTracking())
    }

    private fun startTracking(): Boolean {
        val started = DriveTracking.enable(this)
        // Android 11 and later will not hand out "allow all the time" from a
        // dialog: the person has to choose it in the app's own settings, so the
        // screen is opened for them rather than the drive silently going
        // unrecorded when the app is closed.
        if (started && needsBackgroundLocation()) {
            runCatching {
                startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    ),
                )
            }
        }
        return started
    }

    private fun needsBackgroundLocation(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACCESS_BACKGROUND_LOCATION,
            ) != PackageManager.PERMISSION_GRANTED
        }
        return false
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_DRIVE) return
        val result = pendingResult ?: return
        pendingResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        result.success(if (granted) startTracking() else false)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, "listTile")
        super.cleanUpFlutterEngine(flutterEngine)
    }

    companion object {
        private const val CHANNEL = "com.roidnet.mileagetracker/tracking"
        private const val REQUEST_DRIVE = 4211
    }
}
