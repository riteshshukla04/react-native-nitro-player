package com.margelo.nitro.nitroplayer.download

import com.margelo.nitro.nitroplayer.NitroPlayerHost
import com.margelo.nitro.nitroplayer.TrackItem
import com.margelo.nitro.nitroplayer.Variant_NullType_String
import com.margelo.nitro.nitroplayer.storage.toExtraPayload
import com.margelo.nitro.nitroplayer.storage.toPayloadMap
import org.json.JSONObject

// Survives process death inside the worker's inputData so a completed
// download can be recorded even when the in-memory metadata maps are gone.
internal object TrackItemJson {
    // Restoring extraPayload can need Nitro's native code; downloads can run in a process JS never started
    init {
        NitroPlayerHost.prepareNitro()
    }

    fun toJson(track: TrackItem): String =
        JSONObject()
            .apply {
                put("id", track.id)
                put("title", track.title)
                put("artist", track.artist)
                put("album", track.album)
                put("duration", track.duration)
                put("url", track.url)
                track.artwork?.asSecondOrNull()?.let { put("artwork", it) }
                track.extraPayload?.let { payload ->
                    put("extraPayload", JSONObject(payload.toPayloadMap()))
                }
            }.toString()

    fun fromJson(json: String): TrackItem? =
        try {
            val obj = JSONObject(json)
            val artworkStr = obj.optString("artwork")
            val extraPayload = obj.optJSONObject("extraPayload")?.toExtraPayload()
            TrackItem(
                id = obj.getString("id"),
                title = obj.getString("title"),
                artist = obj.getString("artist"),
                album = obj.getString("album"),
                duration = obj.getDouble("duration"),
                url = obj.getString("url"),
                artwork = if (artworkStr.isNullOrEmpty()) null else Variant_NullType_String.create(artworkStr),
                extraPayload = extraPayload,
            )
        } catch (e: Exception) {
            null
        }
}
