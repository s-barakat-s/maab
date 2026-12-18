package com.mahmoudelnahrawy.tasbeh

import android.app.Activity
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Narrowly scoped Radio network-state channel: `tasbeh/radio_network`.
 *
 * Registered only from [MainActivity.configureFlutterEngine], i.e. the main
 * application engine; the Tasbeeh overlay engine never registers it. Uses
 * only the platform's default-network state — no HTTP probes, no Wi-Fi SSID
 * lookups, no location or dangerous permissions.
 *
 * Wire representation of states:
 *  - "wifi": the current default network has TRANSPORT_WIFI
 *  - "other": a default network exists but is not Wi-Fi (cellular, VPN,
 *    Ethernet, or otherwise ambiguous)
 *  - "unavailable": no default network (also delivered on onLost)
 *  - "unknown": state could not be determined
 *
 * Late native events are dropped by the registration guard: after
 * stopMonitoring unregisters the callback, [postState] refuses to send, so
 * obsolete callbacks cannot overwrite newer default-network state.
 */
class RadioNetworkPlugin(private val activity: Activity) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var callback: ConnectivityManager.NetworkCallback? = null

    private val connectivityManager: ConnectivityManager?
        get() = activity.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager

    fun attach(engine: FlutterEngine) {
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "tasbeh/radio_network")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getNetworkState" -> {
                    mainHandler.execute { result.success(currentState()) }
                }
                "startMonitoring" -> {
                    mainHandler.execute {
                        startMonitoring()
                        result.success(null)
                    }
                }
                "stopMonitoring" -> {
                    mainHandler.execute {
                        stopMonitoring()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun currentState(): String {
        val manager = connectivityManager ?: return "unknown"
        return try {
            val network: Network? = manager.activeNetwork
            val capabilities: NetworkCapabilities? =
                network?.let { manager.getNetworkCapabilities(it) }
            when {
                capabilities == null -> "unavailable"
                capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                else -> "other"
            }
        } catch (_: Exception) {
            "unknown"
        }
    }

    private fun startMonitoring() {
        if (callback != null) return
        val manager = connectivityManager ?: return
        val networkCallback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(
                network: Network,
                capabilities: NetworkCapabilities,
            ) {
                postState(
                    if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                        "wifi"
                    } else {
                        "other"
                    }
                )
            }

            override fun onLost(network: Network) {
                postState("unavailable")
            }
        }
        try {
            manager.registerDefaultNetworkCallback(networkCallback)
            callback = networkCallback
        } catch (_: Exception) {
            callback = null
        }
    }

    private fun stopMonitoring() {
        val registered = callback ?: return
        callback = null
        try {
            connectivityManager?.unregisterNetworkCallback(registered)
        } catch (_: Exception) {
            // Already unregistered or the manager is unavailable.
        }
    }

    private fun postState(state: String) {
        // Registration guard: events after stopMonitoring are dropped.
        if (callback == null) return
        mainHandler.execute {
            if (callback == null) return@execute
            channel?.invokeMethod("networkStateChanged", state)
        }
    }
}

private fun Handler.execute(block: () -> Unit) {
    if (Looper.myLooper() == looper) {
        block()
    } else {
        post(block)
    }
}
