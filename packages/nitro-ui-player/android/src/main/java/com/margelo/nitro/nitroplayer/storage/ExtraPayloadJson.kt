package com.margelo.nitro.nitroplayer.storage

import com.margelo.nitro.core.AnyJSON
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

// `TrackItem.extraPayload` is `Map<String, AnyJSON>` in Nitro 1.0: each value is encoded JSON.

/** `TrackItem.extraPayload` restored from the JSON nitro-player-core saves it as. */
internal fun JSONObject.toExtraPayload(): Map<String, AnyJSON> = keys().asSequence().associateWith { key -> AnyJSON(encode(opt(key))) }

/** `TrackItem.extraPayload` as plain maps, lists and values, for nitro-player-core to save as JSON. */
internal fun Map<String, AnyJSON>.toPayloadMap(): Map<String, Any?> =
    mapValues { (_, json) -> toPlainValue(runCatching { JSONTokener(json.stringRepresentation).nextValue() }.getOrNull()) }

private fun toPlainValue(value: Any?): Any? =
    when (value) {
        null, JSONObject.NULL -> null
        is JSONObject -> value.keys().asSequence().associateWith { key -> toPlainValue(value.opt(key)) }
        is JSONArray -> List(value.length()) { index -> toPlainValue(value.opt(index)) }
        is Number -> value.toDouble()
        else -> value
    }

private fun encode(value: Any?): String =
    when (value) {
        null, JSONObject.NULL -> "null"
        is String -> JSONObject.quote(value)
        is Number -> JSONObject.numberToString(value)
        else -> value.toString()
    }
