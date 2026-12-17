package net.chreekat.chartta.core

import android.Manifest
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import org.json.JSONObject
import org.maplibre.android.MapLibre
import java.io.File

class MainActivity : ComponentActivity(), LocationListener {
    private var screen by mutableStateOf<JSONObject?>(null)
    private val map = MapHandle()
    private val handler = Handler(Looper.getMainLooper())
    private val clock = object : Runnable {
        override fun run() {
            send(event("tick"))
            handler.postDelayed(this, 5000)
        }
    }
    private val locations by lazy { getSystemService(LocationManager::class.java) }
    private val permission =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { listen() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MapLibre.getInstance(this)
        // Where `adb push` can write without root.
        val archive = File(getExternalFilesDir(null), "maastokartta.pmtiles")
        Core.start(File(filesDir, "chartta.sqlite").path, archive.path)
        send(event("look"))
        setContent {
            Box(Modifier.fillMaxSize().background(Color.Black).safeDrawingPadding()) {
                val shown = screen
                if (!archive.exists()) {
                    BasicText(
                        "NO MAP AT ${archive.path}",
                        Modifier.align(Alignment.Center),
                        TextStyle(color = Color(0xFF33FF33), fontFamily = FontFamily.Monospace),
                    )
                } else if (shown != null) {
                    Shell(shown, map, ::send)
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        handler.postDelayed(clock, 5000)
        if (permitted()) {
            listen()
        } else {
            permission.launch(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
            )
        }
    }

    override fun onStop() {
        super.onStop()
        handler.removeCallbacks(clock)
        locations.removeUpdates(this)
    }

    private fun permitted() =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** Starts following the phone's location, or tells the core why it cannot. */
    private fun listen() {
        if (!permitted()) {
            send(event("locationRefused"))
        } else if (!locations.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
            send(event("locationOff"))
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0f, this)
        } else {
            send(event("trackingStarted"))
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0f, this)
        }
    }

    override fun onLocationChanged(location: Location) = send(event("fix").put("fix", fix(location)))

    override fun onProviderDisabled(provider: String) = send(event("locationOff"))

    override fun onProviderEnabled(provider: String) = send(event("trackingStarted"))

    private fun fix(location: Location): JSONObject =
        JSONObject()
            .put("place", JSONObject().put("lat", location.latitude).put("lon", location.longitude))
            .put("accuracyM", location.accuracy.toDouble())
            .put("atMillis", location.time)

    /** Asks the phone for one fix and answers the core with it, or with none. */
    private fun fixOnce(answer: String) {
        if (!permitted()) {
            send(event(answer))
            return
        }
        locations.getCurrentLocation(LocationManager.GPS_PROVIDER, null, mainExecutor) { location ->
            send(if (location == null) event(answer) else event(answer).put("fix", fix(location)))
        }
    }

    private fun send(event: JSONObject) {
        val answer = Core.send(event)
        answer.optJSONObject("screen")?.let { screen = it }
        val effects = answer.optJSONArray("effects") ?: return
        for (effect in effects.objects()) {
            when (effect?.getString("type")) {
                "faceNorth" -> map.faceNorth()
                "centerOn" -> map.centerOn(effect.getJSONObject("place"))
                "locate" -> fixOnce("located")
                "checkFix" -> fixOnce("checked")
            }
        }
    }
}
