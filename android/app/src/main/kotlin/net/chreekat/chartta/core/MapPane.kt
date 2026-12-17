package net.chreekat.chartta.core

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotateRad
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.json.JSONArray
import org.json.JSONObject
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.RasterLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.LineString
import org.maplibre.geojson.Point
import org.maplibre.geojson.Polygon

/** The TSD's ownship blue. */
val ownshipBlue = Color(0xFF00BFFF)

/** The map engine, once there is one, for the effects the core asks for. */
class MapHandle {
    var map: MapLibreMap? = null

    fun faceNorth() {
        map?.moveCamera(CameraUpdateFactory.bearingTo(0.0))
    }

    fun centerOn(place: JSONObject) {
        map?.moveCamera(CameraUpdateFactory.newLatLng(place.latLng()))
    }

    /** Zooms in by these levels, or out when they are negative, about the center. */
    fun zoomBy(levels: Double) {
        map?.moveCamera(CameraUpdateFactory.zoomBy(levels))
    }
}

fun JSONObject.latLng() = LatLng(getDouble("lat"), getDouble("lon"))

private fun JSONArray.points(): List<Point> =
    objects().map { Point.fromLngLat(it!!.getDouble("lon"), it.getDouble("lat")) }

private const val routeSource = "route"
private const val directSource = "direct"
private const val accuracySource = "accuracy"

/**
 * The map as the core describes it in [state], drawn by MapLibre, with the marks over it. Its gestures are a
 * pan and a pinch, and a turn while north is not up; a tap and a boxing drag go to the core when it takes them.
 * While [preview] holds places, the map shows them inside [previewPadding] and nothing moves it.
 */
@Composable
fun MapPane(
    state: JSONObject,
    ink: Color,
    preview: JSONArray?,
    previewPadding: Rect,
    handle: MapHandle,
    send: (JSONObject) -> Unit,
) {
    val density = LocalDensity.current.density
    val measurer = rememberTextMeasurer()
    var moves by remember { mutableIntStateOf(0) }
    var box by remember { mutableStateOf<Rect?>(null) }
    var before by remember { mutableStateOf<CameraPosition?>(null) }
    val current = remember { arrayOf(state) }
    val previewing = remember { booleanArrayOf(false) }
    current[0] = state
    previewing[0] = preview != null

    /** The number of the waypoint whose mark is nearest [at], within a finger's reach. */
    fun waypointAt(at: Offset): Int? {
        val map = handle.map ?: return null
        return current[0].getJSONArray("waypoints").objects()
            .map { it!! }
            .map { it to map.projection.toScreenLocation(it.getJSONObject("place").latLng()) }
            .map { (waypoint, point) -> waypoint to (Offset(point.x, point.y) - at).getDistance() }
            .filter { it.second <= 24 * density }
            .minByOrNull { it.second }
            ?.first?.getInt("index")
    }

    Box(Modifier.fillMaxSize()) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { context ->
                MapView(context).apply {
                    onCreate(null)
                    onStart()
                    onResume()
                    getMapAsync { map ->
                        handle.map = map
                        map.uiSettings.apply {
                            isTiltGesturesEnabled = false
                            isDoubleTapGesturesEnabled = false
                            isQuickZoomGesturesEnabled = false
                            isCompassEnabled = false
                            isLogoEnabled = false
                        }
                        state.optJSONObject("camera")?.let { camera ->
                            map.cameraPosition = CameraPosition.Builder()
                                .target(camera.getJSONObject("center").latLng())
                                .zoom(camera.getDouble("zoom"))
                                .bearing(camera.getDouble("bearing"))
                                .build()
                        }
                        map.setStyle(Style.Builder().fromJson(state.getJSONObject("style").toString())) { style ->
                            for (source in listOf(accuracySource, routeSource, directSource)) {
                                style.addSource(GeoJsonSource(source))
                            }
                            style.addLayer(FillLayer(accuracySource, accuracySource))
                            style.addLayer(LineLayer(routeSource, routeSource))
                            style.addLayer(LineLayer(directSource, directSource))
                            moves++
                        }
                        map.addOnCameraMoveListener { moves++ }
                        map.addOnCameraIdleListener {
                            val position = map.cameraPosition
                            val target = position.target ?: return@addOnCameraIdleListener
                            // MapLibre gives meters per physical pixel; the core counts in dp.
                            send(
                                event("scaled")
                                    .put("metersPerPixel", map.projection.getMetersPerPixelAtLatitude(target.latitude) * density)
                                    .put("width", (width / density).toDouble())
                                    .put("height", (height / density).toDouble()),
                            )
                            if (!previewing[0]) {
                                send(
                                    event("cameraRest")
                                        .put("center", JSONObject().put("lat", target.latitude).put("lon", target.longitude))
                                        .put("zoom", position.zoom)
                                        .put("bearing", position.bearing),
                                )
                            }
                        }
                        map.addOnMapClickListener { place ->
                            if (current[0].getBoolean("tap")) {
                                val point = map.projection.toScreenLocation(place)
                                val tap = event("tap")
                                    .put("place", JSONObject().put("lat", place.latitude).put("lon", place.longitude))
                                waypointAt(Offset(point.x, point.y))?.let { tap.put("waypoint", it) }
                                send(tap)
                            }
                            true
                        }
                    }
                }
            },
            update = {
                val map = handle.map
                val style = map?.style
                if (map != null && style != null && style.isFullyLoaded) {
                    val following = state.getBoolean("following")
                    map.uiSettings.isRotateGesturesEnabled = !state.getBoolean("northUp") && preview == null
                    map.uiSettings.isScrollGesturesEnabled = !following && preview == null
                    map.uiSettings.isZoomGesturesEnabled = preview == null
                    style.getLayerAs<RasterLayer>(state.getString("layer"))
                        ?.setProperties(PropertyFactory.rasterBrightnessMax(state.getDouble("brightness").toFloat()))
                    val line = android.graphics.Color.argb(
                        (state.getDouble("routeAlpha") * 255).toInt(),
                        (ink.red * 255).toInt(),
                        (ink.green * 255).toInt(),
                        (ink.blue * 255).toInt(),
                    )
                    val route = state.getJSONArray("route").points()
                    style.getSourceAs<GeoJsonSource>(routeSource)?.setGeoJson(
                        if (route.size > 1) Feature.fromGeometry(LineString.fromLngLats(route)) else null,
                    )
                    style.getLayerAs<LineLayer>(routeSource)
                        ?.setProperties(PropertyFactory.lineColor(line), PropertyFactory.lineWidth(2.5f))
                    val here = state.optJSONObject("here")
                    val direct = state.optJSONObject("direct")
                    style.getSourceAs<GeoJsonSource>(directSource)?.setGeoJson(
                        if (here != null && direct != null) {
                            Feature.fromGeometry(LineString.fromLngLats(JSONArray().put(here).put(direct).points()))
                        } else {
                            null
                        },
                    )
                    style.getLayerAs<LineLayer>(directSource)?.setProperties(
                        PropertyFactory.lineColor(android.graphics.Color.rgb(ink.red, ink.green, ink.blue)),
                        PropertyFactory.lineWidth(2.5f),
                    )
                    val accuracy = state.optJSONArray("accuracy")
                    style.getSourceAs<GeoJsonSource>(accuracySource)?.setGeoJson(
                        accuracy?.let { Feature.fromGeometry(Polygon.fromLngLats(listOf(it.points()))) },
                    )
                    style.getLayerAs<FillLayer>(accuracySource)?.setProperties(
                        PropertyFactory.fillColor(android.graphics.Color.rgb(0, 0xBF, 0xFF)),
                        PropertyFactory.fillOpacity(0.15f),
                    )
                }
            },
        )

        // The preview takes the map, north up, and gives it back as it was.
        LaunchedEffect(preview?.toString()) {
            val map = handle.map ?: return@LaunchedEffect
            if (preview != null) {
                if (before == null) before = map.cameraPosition
                val places = preview.objects().map { it!!.latLng() }
                if (places.size == 1) {
                    map.moveCamera(CameraUpdateFactory.newLatLng(places.first()))
                } else if (places.size > 1) {
                    map.moveCamera(
                        CameraUpdateFactory.newLatLngBounds(
                            LatLngBounds.Builder().includes(places).build(),
                            0.0,
                            0.0,
                            previewPadding.left.toInt(),
                            previewPadding.top.toInt(),
                            previewPadding.right.toInt(),
                            previewPadding.bottom.toInt(),
                        ),
                    )
                }
            } else {
                before?.let { map.cameraPosition = it }
                before = null
            }
        }

        // Following: the map's center is the position.
        val here = state.optJSONObject("here")
        LaunchedEffect(state.getBoolean("following"), here?.toString()) {
            if (state.getBoolean("following") && here != null && preview == null) handle.centerOn(here)
        }

        val selecting = state.getBoolean("dragSelects")
        Canvas(
            Modifier.fillMaxSize().then(
                if (selecting) {
                    Modifier.pointerInput(Unit) {
                        var start = Offset.Zero
                        detectDragGestures(
                            onDragStart = { start = it },
                            onDragEnd = { box = null },
                            onDragCancel = { box = null },
                        ) { change, _ ->
                            val drawn = Rect(
                                minOf(start.x, change.position.x),
                                minOf(start.y, change.position.y),
                                maxOf(start.x, change.position.x),
                                maxOf(start.y, change.position.y),
                            )
                            box = drawn
                            val map = handle.map ?: return@detectDragGestures
                            val inside = JSONArray()
                            for (waypoint in current[0].getJSONArray("waypoints").objects()) {
                                val point = map.projection.toScreenLocation(waypoint!!.getJSONObject("place").latLng())
                                if (drawn.contains(Offset(point.x, point.y))) inside.put(waypoint.getInt("index"))
                            }
                            send(event("box").put("waypoints", inside))
                        }
                    }
                } else {
                    Modifier
                },
            ),
        ) {
            val map = handle.map ?: return@Canvas
            // Redrawn as the map moves under the marks.
            moves
            fun at(place: JSONObject): Offset {
                val point = map.projection.toScreenLocation(place.latLng())
                return Offset(point.x, point.y)
            }
            val lineInk = ink.copy(alpha = state.getDouble("routeAlpha").toFloat())
            for (chevron in state.getJSONArray("chevrons").objects()) {
                val bearing = Math.toRadians(map.cameraPosition.bearing).toFloat()
                chevron(at(chevron!!.getJSONObject("at")), chevron.getDouble("heading").toFloat() - bearing, lineInk)
            }
            for (waypoint in state.getJSONArray("waypoints").objects()) {
                waypoint(measurer, at(waypoint!!.getJSONObject("place")), waypoint, ink)
            }
            state.optJSONObject("here")?.let { ownship(at(it), state.getBoolean("hereStale")) }
            box?.let { drawRect(ink, it.topLeft, it.size, style = Stroke(2.dp.toPx())) }
        }
    }
}

/** A route leg's chevron, pointing along it. */
private fun DrawScope.chevron(at: Offset, heading: Float, ink: Color) {
    val half = 6.dp.toPx()
    rotateRad(heading, at) {
        val path = Path().apply {
            moveTo(at.x - half, at.y + half / 2)
            lineTo(at.x, at.y - half / 2)
            lineTo(at.x + half, at.y + half / 2)
        }
        drawPath(path, Color.Black, style = Stroke(5.dp.toPx()))
        drawPath(path, ink, style = Stroke(2.5.dp.toPx()))
    }
}

/** A waypoint's hollow symbol, and its label ending at the point, in inverse video while highlighted. */
private fun DrawScope.waypoint(measurer: TextMeasurer, at: Offset, waypoint: JSONObject, ink: Color) {
    val radius = when (waypoint.getString("type")) {
        "waypoint" -> 5.dp.toPx()
        else -> 7.dp.toPx()
    }
    drawCircle(Color.Black, radius, at, style = Stroke(5.dp.toPx()))
    drawCircle(ink, radius, at, style = Stroke(2.dp.toPx()))
    if (waypoint.getString("type") != "waypoint") {
        drawLine(ink, at - Offset(radius, 0f), at + Offset(radius, 0f), 2.dp.toPx())
    }
    val inverse = waypoint.getBoolean("highlighted")
    val label = measurer.measure(waypoint.getString("text"), labelStyle(if (inverse) Color.Black else ink))
    val corner = Offset(at.x - radius - 4.dp.toPx() - label.size.width, at.y - label.size.height / 2)
    drawRect(if (inverse) ink else Color.Black, corner, Size(label.size.width.toFloat(), label.size.height.toFloat()))
    drawText(label, topLeft = corner)
}

/** The phone's position, dimmed once it is not current. */
private fun DrawScope.ownship(at: Offset, stale: Boolean) {
    val blue = ownshipBlue.copy(alpha = if (stale) 0.5f else 1f)
    drawCircle(Color.Black, 8.dp.toPx(), at, style = Stroke(5.dp.toPx()))
    drawCircle(blue, 8.dp.toPx(), at, style = Stroke(2.5.dp.toPx()))
    drawCircle(blue, 2.dp.toPx(), at)
}
