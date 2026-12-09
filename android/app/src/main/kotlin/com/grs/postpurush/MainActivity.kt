package com.grs.postpurush

import android.app.ActivityManager
import android.content.Context
import android.content.pm.PackageInfo
import android.content.res.Resources
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes platform details that Flutter cannot read directly without adding
 * heavyweight plugins: app version, physical RAM tier (for motion level
 * selection), active network transport metadata, and Android 13+ splash sync.
 */
class MainActivity : FlutterActivity() {
    private val channel = "com.grs.postpurush/platform"

    override fun onCreate(savedInstanceState: Bundle?) {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
        syncSplashTheme()
    }

    override fun onStop() {
        syncSplashTheme()
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appVersion" -> result.success(appVersion())
                    "deviceMemory" -> result.success(deviceMemory())
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "syncSplashTheme" -> {
                        syncSplashTheme()
                        result.success(true)
                    }
                    "networkInfo" -> result.success(networkInfo())
                    else -> result.notImplemented()
                }
            }
    }

    private fun appVersion(): Map<String, Any> {
        val info: PackageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                android.content.pm.PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf("name" to (info.versionName ?: ""), "code" to code)
    }

    private fun deviceMemory(): Map<String, Any> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo()
        am.getMemoryInfo(mem)
        return mapOf(
            "totalMb" to (mem.totalMem / (1024L * 1024L)).toInt(),
            "lowRam" to am.isLowRamDevice,
        )
    }

    private fun networkInfo(): Map<String, Any?> {
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return emptyMap()
            val network = cm.activeNetwork ?: return mapOf("connected" to false)
            val caps = cm.getNetworkCapabilities(network)
            val link = cm.getLinkProperties(network)
            val transports = mutableListOf<String>()
            if (caps != null) {
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) transports.add("Wi-Fi")
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) transports.add("Cellular")
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) transports.add("Ethernet")
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) transports.add("VPN")
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_BLUETOOTH)) transports.add("Bluetooth")
            }
            val dnsServers = link?.dnsServers?.mapNotNull { it.hostAddress } ?: emptyList()
            val mtu = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) link?.mtu else null
            mapOf(
                "connected" to (caps != null),
                "validated" to (caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) ?: false),
                "metered" to cm.isActiveNetworkMetered,
                "transports" to transports,
                "downstreamKbps" to caps?.linkDownstreamBandwidthKbps,
                "upstreamKbps" to caps?.linkUpstreamBandwidthKbps,
                "interfaceName" to link?.interfaceName,
                "dnsServers" to dnsServers,
                "domains" to link?.domains,
                "mtu" to mtu,
            )
        } catch (_: Throwable) {
            emptyMap()
        }
    }

    /**
     * Aligns Android 13+'s launcher splash screen with PostPurush's saved
     * `theme.mode` (`light`, `dark`, `system`) so cold starts never flash the
     * wrong polarity when the app overrides the system theme.
     */
    private fun syncSplashTheme() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val mode = prefs.all["flutter.theme.mode"] as? String ?: "system"
        val theme = when (mode) {
            "light" -> R.style.PostPurushSplashLight
            "dark" -> R.style.PostPurushSplashDark
            else -> Resources.ID_NULL
        }
        try {
            splashScreen.setSplashScreenTheme(theme)
        } catch (_: Throwable) {
            // Best effort: falls back to system night mode theme.
        }
    }
}
