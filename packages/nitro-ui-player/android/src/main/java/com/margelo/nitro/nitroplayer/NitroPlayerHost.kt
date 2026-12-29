package com.margelo.nitro.nitroplayer

import android.app.Activity
import android.content.Context
import com.margelo.nitro.renderer.AndroidHost
import com.margelo.nitroui.runtime.BuildConfig
import com.margelo.nitroui.runtime.R

/**
 * What the shared player code in nitro-player-core needs from NitroUI. `AndroidHost` throws until the
 * NitroUI Activity attaches, so the context and activity are null before then.
 */
internal object NitroPlayerHost {
    val applicationContext: Context?
        get() = runCatching { AndroidHost.context.applicationContext }.getOrNull()

    val currentActivity: Activity?
        get() = runCatching { AndroidHost.activity }.getOrNull()

    val isDebugBuild: Boolean
        get() = BuildConfig.DEBUG

    /** Strings the notification and Android Auto buttons show, compiled into NitroUI's runtime library. */
    object Strings {
        val previousTrack: Int
            get() = R.string.nitro_player_previous_track
        val nextTrack: Int
            get() = R.string.nitro_player_next_track
        val skipBackSeconds: Int
            get() = R.string.nitro_player_skip_back_seconds
        val skipForwardSeconds: Int
            get() = R.string.nitro_player_skip_forward_seconds
    }

    /** Nitro 1.0's structs and AnyJSON are plain Kotlin, and NitroUI loads its runtime library itself. */
    fun prepareNitro() = Unit

    /** NitroUI starts JavaScript only with its Activity, so there is nothing to start for the car. */
    fun startJsRuntimeIfNeeded(context: Context) = Unit

    /** NitroUI has no headless tasks to keep JavaScript running without its Activity. */
    fun updateJsKeepAlive(
        context: Context,
        wanted: Boolean,
    ) = Unit
}
