package com.kalkan.kalkanmobile

import android.Manifest
import android.app.NotificationManager
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val ROLE_REQUEST = 4102
private const val NOTIFICATION_REQUEST = 4103

/** Arama kontrolünü açıp kapatan köprü (lib/calls/call_check.dart). */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingUrl: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kalkan/call_check")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(status())
                    "enable" -> enable(call.argument<String>("apiUrl"), result)
                    "disable" -> {
                        CallCheck.setEnabled(this, false)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun roleManager(): RoleManager? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val manager = getSystemService(RoleManager::class.java)
        return manager.takeIf { it.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) }
    }

    private fun holdsRole() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
        roleManager()?.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) == true

    private fun canNotify() =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    private fun status() = when {
        roleManager() == null -> "unsupported"
        CallCheck.isEnabled(this) && holdsRole() && canNotify() -> "on"
        else -> "off"
    }

    private fun enable(apiUrl: String?, result: MethodChannel.Result) {
        if (apiUrl == null || roleManager() == null || pending != null) {
            result.success(false)
            return
        }
        pending = result
        pendingUrl = apiUrl
        if (!canNotify() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
        } else {
            askRole()
        }
    }

    private fun askRole() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || !canNotify()) return finishEnable()
        val manager = roleManager()
        if (manager == null || holdsRole()) return finishEnable()
        startActivityForResult(
            manager.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
            ROLE_REQUEST,
        )
    }

    private fun finishEnable() {
        val granted = holdsRole() && canNotify()
        CallCheck.setEnabled(this, granted, pendingUrl)
        pending?.success(granted)
        pending = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_REQUEST) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            askRole()
        } else {
            finishEnable()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == ROLE_REQUEST) finishEnable()
    }
}
