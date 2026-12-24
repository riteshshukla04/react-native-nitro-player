package com.margelo.nitro.nitroplayer.storage

import com.margelo.nitro.core.AnyMap
import org.json.JSONArray
import org.json.JSONObject

/**
 * Restores an `extraPayload` saved as JSON, nested objects and arrays included,
 * so values like `extraPayload.headers` survive a restart. Numbers stay doubles,
 * as JS numbers are.
 */
internal fun JSONObject.toAnyMap(): AnyMap = AnyMap.fromMap(toPlainMap(), true)

/** `TrackItem.extraPayload` restored from the JSON nitro-player-core saves it as. */
internal fun JSONObject.toExtraPayload(): AnyMap = toAnyMap()

/** `TrackItem.extraPayload` as plain maps, lists and values, for nitro-player-core to save as JSON. */
internal fun AnyMap.toPayloadMap(): Map<String, Any?> = toHashMap()

private fun JSONObject.toPlainMap(): Map<String, Any?> = keys().asSequence().associateWith { key -> toPlainValue(get(key)) }

private fun toPlainValue(value: Any?): Any? =
    when (value) {
        is JSONObject -> value.toPlainMap()
        is JSONArray -> List(value.length()) { index -> toPlainValue(value.get(index)) }
        is Number -> value.toDouble()
        JSONObject.NULL -> null
        else -> value
    }
