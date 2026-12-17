package net.chreekat.chartta.core

import org.json.JSONArray
import org.json.JSONObject
import java.util.TimeZone

/** The Haskell core: every decision the app makes. */
object Core {
    init {
        System.loadLibrary("chartta-core")
    }

    private external fun dispatch(message: ByteArray): ByteArray

    private fun ask(message: JSONObject): JSONObject =
        JSONObject(String(dispatch(message.toString().toByteArray())))

    /** Opens the app over the store and the map archive at these paths. */
    fun start(store: String, archive: String) {
        ask(JSONObject().put("start", JSONObject().put("store", store).put("archive", archive)))
    }

    /** Gives the core an event; its answer holds the screen to draw and the effects to perform. */
    fun send(event: JSONObject): JSONObject {
        val zone = TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 60000
        return ask(JSONObject().put("zone", zone).put("event", event))
    }
}

fun event(type: String): JSONObject = JSONObject().put("type", type)

fun JSONArray.objects(): List<JSONObject?> = List(length()) { optJSONObject(it) }

fun JSONArray.strings(): List<String> = List(length()) { getString(it) }

/** A member's text, or null where it is absent or null. */
fun JSONObject.text(name: String): String? = if (isNull(name)) null else getString(name)
