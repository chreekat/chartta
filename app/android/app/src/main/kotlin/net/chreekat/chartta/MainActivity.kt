package net.chreekat.chartta

import android.Manifest
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // See askNotifications in lib/location/gps.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chartta/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ask" -> {
                        // Granted from the start before Android 13.
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // See phoneNetwork in lib/map/network.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chartta/network")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "metered" -> result.success(
                        getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered,
                    )
                    else -> result.notImplemented()
                }
            }
    }
}
