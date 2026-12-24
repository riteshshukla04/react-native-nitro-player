package com.margelo.nitro.nitroplayer

import android.app.Activity
import android.content.Context
import com.facebook.react.ReactApplication
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.ReactContext
import com.facebook.react.jstasks.HeadlessJsTaskConfig
import com.facebook.react.jstasks.HeadlessJsTaskContext
import com.margelo.nitro.JNIOnLoad
import com.margelo.nitro.NitroModules
import com.margelo.nitro.nitroplayer.core.NitroPlayerLogger

/** What the shared player code in nitro-player-core needs from React Native. */
internal object NitroPlayerHost {
    private const val KEEP_ALIVE_TASK = "NitroPlayerKeepAlive"

    val applicationContext: Context?
        get() = NitroModules.applicationContext

    val currentActivity: Activity?
        get() = NitroModules.applicationContext?.currentActivity

    val isDebugBuild: Boolean
        get() = BuildConfig.DEBUG

    /** Strings the notification and Android Auto buttons show. */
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

    /** `extraPayload` is a JNI-backed AnyMap; a process started without JS has not loaded Nitro's JNI yet. */
    fun prepareNitro() = JNIOnLoad.initializeNativeNitro()

    /** A process started by the car or a controller has no JS runtime until React Native starts one. */
    fun startJsRuntimeIfNeeded(context: Context) {
        val host = (context as? ReactApplication)?.reactHost ?: return
        if (host.currentReactContext == null) host.start()
    }

    private var keepAliveTask: Pair<ReactContext, Int>? = null

    /** Without a resumed activity (car, screen off) RN pauses JS timers; a headless task keeps them running while JS may be needed. */
    fun updateJsKeepAlive(
        context: Context,
        wanted: Boolean,
    ) {
        val reactContext = (context as? ReactApplication)?.reactHost?.currentReactContext
        keepAliveTask?.let { (taskContext, taskId) ->
            val tasks = HeadlessJsTaskContext.getInstance(taskContext)
            if (wanted && taskContext === reactContext && tasks.isTaskRunning(taskId)) return
            if (tasks.isTaskRunning(taskId)) tasks.finishTask(taskId)
            keepAliveTask = null
        }
        if (!wanted || reactContext == null || !reactContext.hasActiveReactInstance()) return
        try {
            val config = HeadlessJsTaskConfig(KEEP_ALIVE_TASK, Arguments.createMap(), 0, true)
            keepAliveTask = reactContext to HeadlessJsTaskContext.getInstance(reactContext).startTask(config)
            NitroPlayerLogger.log("TrackPlayerCore") { "keep-alive task started: ${keepAliveTask?.second}" }
        } catch (e: Exception) {
            NitroPlayerLogger.log("TrackPlayerCore") { "keep-alive task not started: ${e.message}" }
        }
    }
}
