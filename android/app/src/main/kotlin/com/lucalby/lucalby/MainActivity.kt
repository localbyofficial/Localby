package com.lucalby.lucalby

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import java.net.URL
import java.util.concurrent.Executors
import javax.net.ssl.HttpsURLConnection

class MainActivity : FlutterActivity() {
    private var monitor: Monitor? = null
    private var foreground = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "localby/network")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    monitor?.close()
                    if (Build.VERSION.SDK_INT < 23) return
                    monitor = Monitor(events).also { if (foreground) it.start() }
                }
                override fun onCancel(arguments: Any?) {
                    monitor?.close()
                    monitor = null
                }
            })
    }

    override fun onResume() {
        super.onResume()
        foreground = true
        monitor?.start()
    }

    override fun onPause() {
        foreground = false
        monitor?.pause()
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        monitor?.close()
        monitor = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @android.annotation.TargetApi(23)
    private inner class Monitor(private val events: EventChannel.EventSink) {
        private val cm = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
        private val main = Handler(Looper.getMainLooper())
        private val worker = Executors.newSingleThreadExecutor()
        private var active = false
        private var registered = false
        private var revision = 0L
        private var online: Boolean? = null
        private var probing = false
        private var failures = 0
        private val check = Runnable { inspect() }
        private val callback = object : ConnectivityManager.NetworkCallback() {
            private fun changed() {
                main.post { if (active) schedule(250L) }
            }
            override fun onAvailable(network: Network) = changed()
            override fun onLost(network: Network) = changed()
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = changed()
        }

        fun start() {
            if (active) return
            active = true
            registered = runCatching {
                if (Build.VERSION.SDK_INT >= 24) cm.registerDefaultNetworkCallback(callback)
                else cm.registerNetworkCallback(NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(), callback)
            }.isSuccess
            schedule(0L)
        }

        fun pause() {
            active = false
            revision++
            main.removeCallbacks(check)
            if (registered) runCatching { cm.unregisterNetworkCallback(callback) }
            registered = false
        }

        fun close() {
            pause()
            worker.shutdownNow()
        }

        private fun schedule(delay: Long) {
            main.removeCallbacks(check)
            if (active) main.postDelayed(check, delay)
        }

        private fun report(ok: Boolean) {
            if (ok) failures = 0
            else if (online != false && failures == 0) {
                failures = 1
                schedule(1000L)
                return
            }
            if (online != ok) {
                online = ok
                events.success(ok)
            }
            schedule(if (ok) 30000L else 4000L)
        }

        private fun inspect() {
            if (!active) return
            val network = cm.activeNetwork
            val caps = cm.getNetworkCapabilities(network)
            if (network == null) {
                revision++
                report(false)
                return
            }
            if (caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true) {
                revision++
                report(true)
                return
            }
            if (probing) return
            probing = true
            val ticket = ++revision
            worker.execute {
                // A TLS response, even 404, proves reachability. No project ID or user data.
                val reachable = runCatching {
                    val connection = network.openConnection(URL("https://firestore.googleapis.com/")) as HttpsURLConnection
                    try {
                        connection.requestMethod = "HEAD"
                        connection.connectTimeout = 2500
                        connection.readTimeout = 2500
                        connection.instanceFollowRedirects = false
                        connection.useCaches = false
                        connection.responseCode in 100..599
                    } finally {
                        connection.disconnect()
                    }
                }.getOrDefault(false)
                main.post {
                    probing = false
                    if (active) {
                        if (ticket != revision || network != cm.activeNetwork) schedule(0L)
                        else report(reachable)
                    }
                }
            }
        }
    }
}
