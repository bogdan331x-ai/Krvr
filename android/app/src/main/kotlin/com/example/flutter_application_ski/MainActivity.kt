package com.example.flutter_application_ski

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var notificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "krvr/map_config",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getAccessToken") {
                val tokenId = resources.getIdentifier("mapbox_access_token", "string", packageName)
                result.success(if (tokenId == 0) null else getString(tokenId))
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "krvr/recording_notification_permission",
        ).setMethodCallHandler { call, result ->
            if (call.method == "isBatteryUnrestricted") {
                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                        power.isIgnoringBatteryOptimizations(packageName),
                )
            } else if (call.method != "requestPermission") {
                result.notImplemented()
            } else if (notificationPermissionResult != null) {
                result.error("request_in_progress", "Notification permission is already being requested.", null)
            } else if (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) {
                notificationPermissionResult = result
                requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    NOTIFICATION_PERMISSION_REQUEST,
                )
            } else {
                result.success(areNotificationsEnabled())
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            notificationPermissionResult?.success(areNotificationsEnabled())
            notificationPermissionResult = null
        }
    }

    private fun areNotificationsEnabled(): Boolean {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return true
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return manager.areNotificationsEnabled()
    }

    override fun onDestroy() {
        notificationPermissionResult?.error(
            "activity_destroyed",
            "Notification permission request was interrupted.",
            null,
        )
        notificationPermissionResult = null
        super.onDestroy()
    }

    private companion object {
        const val NOTIFICATION_PERMISSION_REQUEST = 6024
    }
}
