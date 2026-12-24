package com.margelo.nitro.nitroplayer.download

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat
import com.margelo.nitro.core.NullType
import com.margelo.nitro.nitroplayer.*
import com.margelo.nitro.nitroplayer.core.NitroPlayerLogger
import com.margelo.nitro.nitroplayer.playlist.PlaylistManager
import com.margelo.nitro.nitroplayer.storage.NitroPlayerStorage
import com.margelo.nitro.nitroplayer.storage.toExtraPayload
import com.margelo.nitro.nitroplayer.storage.toPayloadMap
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Manages persistence of downloaded track metadata using file storage
 */
class DownloadDatabase private constructor(
    private val context: Context,
) {
    companion object {
        private const val TAG = "DownloadDatabase"

        // Legacy SharedPreferences keys (migration only)
        private const val LEGACY_PREFS_NAME = "NitroPlayerDownloads"
        private const val LEGACY_KEY_DOWNLOADED_TRACKS = "downloaded_tracks"
        private const val LEGACY_KEY_PLAYLIST_TRACKS = "playlist_tracks"

        @Volatile
        private var instance: DownloadDatabase? = null

        fun getInstance(context: Context): DownloadDatabase =
            instance ?: synchronized(this) {
                instance ?: DownloadDatabase(context.applicationContext).also { instance = it }
            }
    }

    private val downloadedTracks = mutableMapOf<String, DownloadedTrackRecord>()

    /**
     * Memoized `File.exists()` verdicts, keyed by track ID.
     *
     * Queue building asks "is this downloaded?" once per track, and each answer used to
     * cost a stat() — O(playlist) syscalls per rebuild, on the main looper. Records only
     * change through this class, so the verdict is cached and dropped in [saveToDisk].
     */
    private val existenceCache = mutableMapOf<String, Boolean>()
    private val playlistTracks = mutableMapOf<String, MutableSet<String>>()
    private val fileManager = DownloadFileManager.getInstance(context)
    // Single-threaded so rapid saves cannot land out of order and persist a stale snapshot
    @OptIn(ExperimentalCoroutinesApi::class)
    private val ioScope = CoroutineScope(Dispatchers.IO.limitedParallelism(1) + SupervisorJob())

    init {
        // Restoring saved extraPayloads can need Nitro's native code, which a process started without JS has not loaded
        NitroPlayerHost.prepareNitro()
        loadFromDisk()
        forgetExistenceOnVolumeChange()
    }

    /** An SD card going in or out changes which files exist without any record changing. */
    private fun forgetExistenceOnVolumeChange() {
        val filter =
            IntentFilter().apply {
                addAction(Intent.ACTION_MEDIA_MOUNTED)
                addAction(Intent.ACTION_MEDIA_UNMOUNTED)
                addAction(Intent.ACTION_MEDIA_EJECT)
                addAction(Intent.ACTION_MEDIA_REMOVED)
                addAction(Intent.ACTION_MEDIA_BAD_REMOVAL)
                addDataScheme("file")
            }
        val receiver =
            object : BroadcastReceiver() {
                override fun onReceive(
                    context: Context,
                    intent: Intent,
                ) {
                    synchronized(this@DownloadDatabase) { existenceCache.clear() }
                }
            }
        ContextCompat.registerReceiver(context, receiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    /** Missing for good, as opposed to on an SD card that isn't inserted right now. */
    private fun isFileDeleted(path: String): Boolean = File(path).let { !it.exists() && !fileManager.isOnMissingVolume(it) }

    // Save Operations
    fun saveDownloadedTrack(
        track: DownloadedTrack,
        playlistId: String?,
    ) {
        synchronized(this) {
            val record =
                DownloadedTrackRecord(
                    trackId = track.trackId,
                    originalTrack = trackItemToRecord(track.originalTrack),
                    localPath = track.localPath,
                    localArtworkPath = track.localArtworkPath?.asSecondOrNull(),
                    downloadedAt = track.downloadedAt,
                    fileSize = track.fileSize,
                    storageLocation = track.storageLocation.name,
                )

            downloadedTracks[track.trackId] = record

            // Associate with playlist if provided
            playlistId?.let {
                if (playlistTracks[it] == null) {
                    playlistTracks[it] = mutableSetOf()
                }
                playlistTracks[it]?.add(track.trackId)
            }

            saveToDisk()
        }
    }

    // Query Operations
    fun isTrackDownloaded(trackId: String): Boolean {
        synchronized(this) {
            val record = downloadedTracks[trackId] ?: return false
            return cachedFileExists(trackId, record.localPath)
        }
    }

    /** Caller must hold the monitor. */
    private fun cachedFileExists(
        trackId: String,
        path: String,
    ): Boolean = existenceCache.getOrPut(trackId) { File(path).exists() }

    /** Count via the memoized existence cache — no per-record stat() on the caller's thread. */
    fun countDownloadedTracks(): Int =
        synchronized(this) {
            downloadedTracks.count { (trackId, record) -> cachedFileExists(trackId, record.localPath) }
        }

    fun isPlaylistDownloaded(playlistId: String): Boolean {
        synchronized(this) {
            val trackIds = playlistTracks[playlistId] ?: return false
            if (trackIds.isEmpty()) return false

            // Get original playlist to check all tracks
            val playlist = PlaylistManager.getInstance(context).getPlaylist(playlistId) ?: return false

            // Check if all tracks are downloaded
            return playlist.tracks.all { track ->
                isTrackDownloaded(track.id)
            }
        }
    }

    fun isPlaylistPartiallyDownloaded(playlistId: String): Boolean {
        synchronized(this) {
            val trackIds = playlistTracks[playlistId] ?: return false
            if (trackIds.isEmpty()) return false

            // Check if at least one track is downloaded
            return trackIds.any { trackId ->
                isTrackDownloaded(trackId)
            }
        }
    }

    fun getDownloadedTrack(trackId: String): DownloadedTrack? {
        synchronized(this) {
            val record = downloadedTracks[trackId] ?: return null

            // Verify file still exists (memoized)
            if (!cachedFileExists(trackId, record.localPath)) {
                // File was deleted externally, clean up record
                if (isFileDeleted(record.localPath)) {
                    downloadedTracks.remove(trackId)
                    saveToDisk()
                }
                return null
            }

            return recordToDownloadedTrack(record)
        }
    }

    fun getAllDownloadedTracks(): List<DownloadedTrack> {
        synchronized(this) {
            val validTracks = mutableListOf<DownloadedTrack>()
            val invalidTrackIds = mutableListOf<String>()

            for ((trackId, record) in downloadedTracks) {
                if (File(record.localPath).exists()) {
                    validTracks.add(recordToDownloadedTrack(record))
                } else if (isFileDeleted(record.localPath)) {
                    invalidTrackIds.add(trackId)
                }
            }

            // Clean up invalid records
            if (invalidTrackIds.isNotEmpty()) {
                invalidTrackIds.forEach { downloadedTracks.remove(it) }
                saveToDisk()
            }

            return validTracks
        }
    }

    fun getDownloadedPlaylist(playlistId: String): DownloadedPlaylist? {
        synchronized(this) {
            val trackIds = playlistTracks[playlistId] ?: return null
            if (trackIds.isEmpty()) return null

            val playlist = PlaylistManager.getInstance(context).getPlaylist(playlistId) ?: return null

            val downloadedTracksList = mutableListOf<DownloadedTrack>()
            var totalSize = 0.0

            for (trackId in trackIds) {
                getDownloadedTrack(trackId)?.let { track ->
                    downloadedTracksList.add(track)
                    totalSize += track.fileSize
                }
            }

            if (downloadedTracksList.isEmpty()) return null

            val isComplete = downloadedTracksList.size == playlist.tracks.size

            return DownloadedPlaylist(
                playlistId = playlistId,
                originalPlaylist = convertPlaylistManagerToNitro(playlist),
                downloadedTracks = downloadedTracksList.toTypedArray(),
                totalSize = totalSize,
                downloadedAt = downloadedTracksList.minOfOrNull { it.downloadedAt } ?: System.currentTimeMillis().toDouble(),
                isComplete = isComplete,
            )
        }
    }

    fun getAllDownloadedPlaylists(): List<DownloadedPlaylist> {
        synchronized(this) {
            return playlistTracks.keys.mapNotNull { playlistId ->
                getDownloadedPlaylist(playlistId)
            }
        }
    }

    // Delete Operations
    fun deleteDownloadedTrack(trackId: String) {
        synchronized(this) {
            downloadedTracks[trackId]?.let { record ->
                // Delete the file
                fileManager.deleteFile(record.localPath)

                // Delete artwork if exists
                record.localArtworkPath?.let { artworkPath ->
                    fileManager.deleteFile(artworkPath)
                }
            }

            // Remove from records
            downloadedTracks.remove(trackId)

            // Remove from all playlist associations
            val emptyPlaylists = mutableListOf<String>()
            playlistTracks.forEach { (playlistId, trackIds) ->
                trackIds.remove(trackId)
                if (trackIds.isEmpty()) {
                    emptyPlaylists.add(playlistId)
                }
            }
            emptyPlaylists.forEach { playlistTracks.remove(it) }

            saveToDisk()
        }
    }

    fun deleteDownloadedPlaylist(playlistId: String) {
        synchronized(this) {
            val trackIds = playlistTracks[playlistId]?.toList() ?: return

            // Delete all tracks in the playlist
            for (trackId in trackIds) {
                downloadedTracks[trackId]?.let { record ->
                    fileManager.deleteFile(record.localPath)
                    record.localArtworkPath?.let { fileManager.deleteFile(it) }
                }
                downloadedTracks.remove(trackId)
            }

            // Remove playlist association
            playlistTracks.remove(playlistId)

            saveToDisk()
        }
    }

    fun deleteAllDownloads() {
        synchronized(this) {
            // Delete all files
            for (record in downloadedTracks.values) {
                fileManager.deleteFile(record.localPath)
                record.localArtworkPath?.let { fileManager.deleteFile(it) }
            }

            // Clear all records
            downloadedTracks.clear()
            playlistTracks.clear()

            saveToDisk()
        }
    }

    /** Validates all downloads and removes records for missing files */
    fun syncDownloads(): Int {
        synchronized(this) {
            NitroPlayerLogger.log(TAG, "syncDownloads called")

            val trackIdsToRemove = mutableListOf<String>()

            for ((trackId, record) in downloadedTracks) {
                if (isFileDeleted(record.localPath)) {
                    NitroPlayerLogger.log(TAG, "Missing file for track $trackId: ${record.localPath}")
                    trackIdsToRemove.add(trackId)
                }
            }

            // Remove invalid records
            for (trackId in trackIdsToRemove) {
                downloadedTracks.remove(trackId)

                // Also remove from playlist associations
                val playlistsToClean = mutableListOf<String>()
                for ((playlistId, trackIds) in playlistTracks) {
                    if (trackIds.remove(trackId)) {
                        if (trackIds.isEmpty()) {
                            playlistsToClean.add(playlistId)
                        }
                    }
                }
                playlistsToClean.forEach { playlistTracks.remove(it) }
            }

            if (trackIdsToRemove.isNotEmpty()) {
                saveToDisk()
                NitroPlayerLogger.log(TAG, "Cleaned up ${trackIdsToRemove.size} orphaned records")
            } else {
                NitroPlayerLogger.log(TAG, "All downloads are valid")
            }

            return trackIdsToRemove.size
        }
    }

    // Persistence — called while holding synchronized(this); snapshots data then writes on IO.
    private fun saveToDisk() {
        // Every record mutation funnels through here, so this is the one place that has
        // to drop memoized File.exists() verdicts.
        existenceCache.clear()
        val trackSnapshot = downloadedTracks.toMap()
        val playlistSnapshot = playlistTracks.mapValues { it.value.toSet() }
        ioScope.launch {
            try {
                val tracksJson = JSONObject()
                for ((trackId, record) in trackSnapshot) {
                    tracksJson.put(trackId, record.toJson())
                }

                val playlistJson = JSONObject()
                for ((playlistId, trackIds) in playlistSnapshot) {
                    playlistJson.put(playlistId, JSONArray(trackIds.toList()))
                }

                val wrapper =
                    JSONObject().apply {
                        put("downloadedTracks", tracksJson)
                        put("playlistTracks", playlistJson)
                    }
                NitroPlayerStorage.write(context, "downloads.json", wrapper.toString())
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private fun loadFromDisk() {
        // 1. Try new JSON file (post-migration)
        val json = NitroPlayerStorage.read(context, "downloads.json")
        if (json != null) {
            try {
                val wrapper = JSONObject(json)

                val tracksJson = wrapper.optJSONObject("downloadedTracks")
                if (tracksJson != null) {
                    for (trackId in tracksJson.keys()) {
                        val record = DownloadedTrackRecord.fromJson(tracksJson.getJSONObject(trackId))
                        downloadedTracks[trackId] = record
                    }
                }

                val playlistJson = wrapper.optJSONObject("playlistTracks")
                if (playlistJson != null) {
                    for (playlistId in playlistJson.keys()) {
                        val trackIdsArray = playlistJson.getJSONArray(playlistId)
                        val trackIds = mutableSetOf<String>()
                        for (i in 0 until trackIdsArray.length()) {
                            trackIds.add(trackIdsArray.getString(i))
                        }
                        playlistTracks[playlistId] = trackIds
                    }
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
            return
        }

        // 2. Migrate from SharedPreferences (one-time, existing installs)
        val prefs = context.getSharedPreferences(LEGACY_PREFS_NAME, Context.MODE_PRIVATE)
        var didMigrate = false

        val tracksString = prefs.getString(LEGACY_KEY_DOWNLOADED_TRACKS, null)
        if (tracksString != null) {
            try {
                val tracksJson = JSONObject(tracksString)
                for (trackId in tracksJson.keys()) {
                    val record = DownloadedTrackRecord.fromJson(tracksJson.getJSONObject(trackId))
                    downloadedTracks[trackId] = record
                }
                prefs.edit().remove(LEGACY_KEY_DOWNLOADED_TRACKS).apply()
                didMigrate = true
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        val playlistString = prefs.getString(LEGACY_KEY_PLAYLIST_TRACKS, null)
        if (playlistString != null) {
            try {
                val playlistJson = JSONObject(playlistString)
                for (playlistId in playlistJson.keys()) {
                    val trackIdsArray = playlistJson.getJSONArray(playlistId)
                    val trackIds = mutableSetOf<String>()
                    for (i in 0 until trackIdsArray.length()) {
                        trackIds.add(trackIdsArray.getString(i))
                    }
                    playlistTracks[playlistId] = trackIds
                }
                prefs.edit().remove(LEGACY_KEY_PLAYLIST_TRACKS).apply()
                didMigrate = true
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        if (didMigrate) {
            saveToDisk()
        }
    }

    // Conversion Helpers
    private fun trackItemToRecord(track: TrackItem): TrackItemRecord {
        val extraPayloadJson =
            track.extraPayload?.let { payload ->
                val extraPayloadMap = payload.toPayloadMap()
                JSONObject(extraPayloadMap)
            }

        return TrackItemRecord(
            id = track.id,
            title = track.title,
            artist = track.artist,
            album = track.album,
            duration = track.duration,
            url = track.url,
            artwork = track.artwork?.asSecondOrNull(),
            extraPayload = extraPayloadJson,
        )
    }

    private fun recordToTrackItem(record: TrackItemRecord): TrackItem {
        val artworkVariant =
            if (record.artwork != null) {
                Variant_NullType_String.create(record.artwork)
            } else {
                null
            }

        val extraPayload = record.extraPayload?.toExtraPayload()

        return TrackItem(
            id = record.id,
            title = record.title,
            artist = record.artist,
            album = record.album,
            duration = record.duration,
            url = record.url,
            artwork = artworkVariant,
            extraPayload = extraPayload,
        )
    }

    private fun recordToDownloadedTrack(record: DownloadedTrackRecord): DownloadedTrack {
        val localArtworkVariant =
            if (record.localArtworkPath != null) {
                Variant_NullType_String.create(record.localArtworkPath)
            } else {
                null
            }

        return DownloadedTrack(
            trackId = record.trackId,
            originalTrack = recordToTrackItem(record.originalTrack),
            localPath = record.localPath,
            localArtworkPath = localArtworkVariant,
            downloadedAt = record.downloadedAt,
            fileSize = record.fileSize,
            storageLocation = StorageLocation.valueOf(record.storageLocation),
        )
    }

    private fun convertPlaylistManagerToNitro(playlist: com.margelo.nitro.nitroplayer.playlist.Playlist): Playlist =
        Playlist(
            id = playlist.id,
            name = playlist.name,
            description = null,
            artwork = null,
            tracks = playlist.tracks.toTypedArray(),
        )
}

// Internal record classes
internal data class DownloadedTrackRecord(
    val trackId: String,
    val originalTrack: TrackItemRecord,
    val localPath: String,
    val localArtworkPath: String?,
    val downloadedAt: Double,
    val fileSize: Double,
    val storageLocation: String,
) {
    fun toJson(): JSONObject =
        JSONObject().apply {
            put("trackId", trackId)
            put("originalTrack", originalTrack.toJson())
            put("localPath", localPath)
            put("localArtworkPath", localArtworkPath)
            put("downloadedAt", downloadedAt)
            put("fileSize", fileSize)
            put("storageLocation", storageLocation)
        }

    companion object {
        fun fromJson(json: JSONObject): DownloadedTrackRecord =
            DownloadedTrackRecord(
                trackId = json.getString("trackId"),
                originalTrack = TrackItemRecord.fromJson(json.getJSONObject("originalTrack")),
                localPath = json.getString("localPath"),
                localArtworkPath = if (json.isNull("localArtworkPath")) null else json.getString("localArtworkPath"),
                downloadedAt = json.getDouble("downloadedAt"),
                fileSize = json.getDouble("fileSize"),
                storageLocation = json.getString("storageLocation"),
            )
    }
}

internal data class TrackItemRecord(
    val id: String,
    val title: String,
    val artist: String,
    val album: String,
    val duration: Double,
    val url: String,
    val artwork: String?,
    val extraPayload: JSONObject?,
) {
    fun toJson(): JSONObject =
        JSONObject().apply {
            put("id", id)
            put("title", title)
            put("artist", artist)
            put("album", album)
            put("duration", duration)
            put("url", url)
            put("artwork", artwork)
            put("extraPayload", extraPayload)
        }

    companion object {
        fun fromJson(json: JSONObject): TrackItemRecord =
            TrackItemRecord(
                id = json.getString("id"),
                title = json.getString("title"),
                artist = json.getString("artist"),
                album = json.getString("album"),
                duration = json.getDouble("duration"),
                url = json.getString("url"),
                artwork = if (json.isNull("artwork")) null else json.getString("artwork"),
                extraPayload =
                    if (json.has("extraPayload") && !json.isNull("extraPayload")) {
                        json.getJSONObject("extraPayload")
                    } else {
                        null
                    },
            )
    }
}
