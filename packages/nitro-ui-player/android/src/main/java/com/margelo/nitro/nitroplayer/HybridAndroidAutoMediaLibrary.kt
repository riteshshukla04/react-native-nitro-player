package com.margelo.nitro.nitroplayer

import com.margelo.nitro.core.Callback
import com.margelo.nitro.core.invoke
import androidx.annotation.Keep
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CommandButton
import com.facebook.proguard.annotations.DoNotStrip
import com.margelo.nitro.core.Promise
import com.margelo.nitro.nitroplayer.core.TrackPlayerCore
import com.margelo.nitro.nitroplayer.core.clearAndroidAutoMediaLibrary
import com.margelo.nitro.nitroplayer.core.setAndroidAutoMediaLibrary
import com.margelo.nitro.nitroplayer.media.MediaSessionManager
import com.margelo.nitro.nitroplayer.media.NitroPlayerMediaBrowserService
import org.json.JSONArray

@DoNotStrip
@Keep
@UnstableApi
class HybridAndroidAutoMediaLibrary : HybridAndroidAutoMediaLibrarySpec() {
    private val core: TrackPlayerCore

    init {
        val context =
            NitroPlayerHost.applicationContext
                ?: throw IllegalStateException("The NitroUI Activity is not attached")
        core = TrackPlayerCore.getInstance(context)
        // Created when JS starts, before the app registers its handlers: resumption is offered again only if it does
        NitroPlayerMediaBrowserService.setResumptionSupported(core.context, false)
    }

    override fun setMediaLibrary(libraryJson: String): Promise<Unit> = Promise.async { core.setAndroidAutoMediaLibrary(libraryJson) }

    override fun clearMediaLibrary(): Promise<Unit> = Promise.async { core.clearAndroidAutoMediaLibrary() }

    override fun onLoadChildren(jsCallback: Callback<(requestId: String, parentId: String) -> Unit>) {
        val callback: (String, String) -> Unit = { requestId, parentId -> jsCallback(requestId, parentId) }
        core.mediaLibraryManager.childrenRequester = callback
    }

    override fun onSearch(jsCallback: Callback<(requestId: String, query: String) -> Unit>) {
        val callback: (String, String) -> Unit = { requestId, query -> jsCallback(requestId, query) }
        core.mediaLibraryManager.searchRequester = callback
        NitroPlayerMediaBrowserService.setSearchSupported(core.context, true)
    }

    override fun resolveRequest(
        requestId: String,
        itemsJson: String,
    ) = core.mediaLibraryManager.resolve(requestId, itemsJson)

    override fun setSessionButtons(buttonsJson: String) {
        val array = JSONArray(buttonsJson)
        val buttons =
            (0 until array.length()).mapNotNull { i ->
                val button = array.getJSONObject(i)
                val icon = ICONS[button.optString("icon")] ?: return@mapNotNull null
                MediaSessionManager.SessionButton(button.getString("action"), button.optString("title"), icon)
            }
        core.enqueue { core.mediaSessionManager?.setSessionButtons(buttons) }
    }

    override fun onSessionButtonPress(jsCallback: Callback<(action: String) -> Unit>) {
        val callback: (String) -> Unit = { action -> jsCallback(action) }
        core.enqueue { core.mediaSessionManager?.onSessionButtonPress = callback }
    }

    override fun onPlaybackResumption(jsCallback: Callback<() -> Unit>) {
        val callback: () -> Unit = { jsCallback() }
        core.mediaLibraryManager.setResumptionRequester(callback)
        NitroPlayerMediaBrowserService.setResumptionSupported(core.context, true)
    }

    companion object : HybridAndroidAutoMediaLibrarySpec.Companion {
        override fun constructor() = HybridAndroidAutoMediaLibrary()
        val ICONS =
            mapOf(
                "heart" to CommandButton.ICON_HEART_UNFILLED,
                "heart_filled" to CommandButton.ICON_HEART_FILLED,
                "star" to CommandButton.ICON_STAR_UNFILLED,
                "star_filled" to CommandButton.ICON_STAR_FILLED,
                "thumb_up" to CommandButton.ICON_THUMB_UP_UNFILLED,
                "thumb_up_filled" to CommandButton.ICON_THUMB_UP_FILLED,
                "plus" to CommandButton.ICON_PLUS,
                "check" to CommandButton.ICON_CHECK_CIRCLE_FILLED,
            )
    }
}
