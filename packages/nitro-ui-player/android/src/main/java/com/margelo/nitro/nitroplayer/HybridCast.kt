@file:Suppress("ktlint:standard:max-line-length")

package com.margelo.nitro.nitroplayer

import com.margelo.nitro.core.Callback
import com.margelo.nitro.core.invoke
import androidx.annotation.Keep
import com.facebook.proguard.annotations.DoNotStrip
import com.margelo.nitro.core.NullType
import com.margelo.nitro.core.Promise
import com.margelo.nitro.nitroplayer.core.TrackPlayerCore
import com.margelo.nitro.nitroplayer.core.configureCast
import com.margelo.nitro.nitroplayer.core.endCastSession
import com.margelo.nitro.nitroplayer.core.getCastDeviceName
import com.margelo.nitro.nitroplayer.core.getCastState
import com.margelo.nitro.nitroplayer.core.isCasting
import com.margelo.nitro.nitroplayer.core.setCastUrlsOnQueue
import com.margelo.nitro.nitroplayer.core.showCastPicker

/**
 * Nitro module exposing the Google Cast control surface to JS. Routing of actual
 * playback to/from the Cast device is handled internally by [TrackPlayerCore]
 * (see `TrackPlayerCast`); this object only forwards Cast-specific calls.
 */
@DoNotStrip
@Keep
class HybridCast : HybridCastSpec() {
    private val applicationContext = NitroPlayerHost.applicationContext
    private val core: TrackPlayerCore

    private val listenerIds = mutableListOf<Long>()
    private val castUrlListenerIds = mutableListOf<Long>()

    init {
        val context =
            applicationContext
                ?: throw IllegalStateException("The NitroUI Activity is not attached")
        core = TrackPlayerCore.getInstance(context)
    }

    override fun configure(receiverApplicationId: String?): Promise<Unit> =
        Promise.async { core.configureCast(receiverApplicationId) }

    override fun isCasting(): Boolean = core.isCasting()

    override fun getCastState(): CastState = core.getCastState()

    override fun getCastDeviceName(): Variant_NullType_String {
        val name = core.getCastDeviceName()
        return if (name != null) {
            Variant_NullType_String.create(name)
        } else {
            Variant_NullType_String.create(NullType.NULL)
        }
    }

    override fun showCastPicker() {
        val activity = NitroPlayerHost.currentActivity ?: return
        activity.runOnUiThread { core.showCastPicker(activity) }
    }

    override fun endCastSession(): Promise<Unit> = Promise.async { core.endCastSession() }

    override fun onCastStateChange(jsCallback: Callback<(state: CastState, deviceName: Variant_NullType_String) -> Unit>) {
        val callback: (CastState, Variant_NullType_String?) -> Unit = { state, deviceName -> jsCallback(state, deviceName ?: Variant_NullType_String.create(NullType.NULL)) }
        // Additive like the other callbacks: replacing would drop the hooks' shared listener.
        val id =
            core.addOnCastStateChangeListener { state, deviceName ->
                callback(state, deviceName?.let { Variant_NullType_String.create(it) })
            }
        listenerIds += id
    }

    override fun onTracksNeedCastUrls(jsCallback: Callback<(tracks: Array<TrackItem>) -> Unit>) {
        val callback: (Array<TrackItem>) -> Unit = { tracks -> jsCallback(tracks) }
        // Replaces any earlier callback; add the new one first so the app never looks unregistered in between.
        val previous = castUrlListenerIds.toList()
        castUrlListenerIds.clear()
        castUrlListenerIds += core.addOnTracksNeedCastUrlsListener { tracks -> callback(tracks.toTypedArray()) }
        previous.forEach { core.removeOnTracksNeedCastUrlsListener(it) }
    }

    // Appended to the player looper now (not from a coroutine), so it lands in JS call order.
    override fun setCastUrls(urls: Map<String, String>): Promise<Unit> {
        val promise = Promise<Unit>()
        core.enqueue {
            try {
                promise.resolve(core.setCastUrlsOnQueue(urls))
            } catch (e: Throwable) {
                promise.reject(e)
            }
        }
        return promise
    }

    override fun dispose() {
        super.dispose()
        listenerIds.forEach { core.removeOnCastStateChangeListener(it) }
        listenerIds.clear()
        castUrlListenerIds.forEach { core.removeOnTracksNeedCastUrlsListener(it) }
        castUrlListenerIds.clear()
    }

    companion object : HybridCastSpec.Companion {
        override fun constructor() = HybridCast()
    }
}
