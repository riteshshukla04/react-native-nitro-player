package com.margelo.nitro.nitroplayer.download

import android.content.Context
import android.net.Uri
import android.os.Environment
import android.os.StatFs
import com.margelo.nitro.nitroplayer.DownloadErrorReason
import com.margelo.nitro.nitroplayer.DownloadStorageInfo
import com.margelo.nitro.nitroplayer.StorageLocation
import java.io.File
import java.io.IOException
import java.util.UUID

/** The app's `customDownloadPath` can't be written to; [reason] says why. */
class DownloadPathException(
    val reason: DownloadErrorReason,
    message: String,
) : IOException(message)

/**
 * Manages file operations for downloaded tracks
 */
class DownloadFileManager private constructor(
    private val context: Context,
) {
    companion object {
        private const val PRIVATE_DOWNLOADS_FOLDER = "NitroPlayerDownloads"
        private const val PUBLIC_DOWNLOADS_FOLDER = "NitroPlayerMusic"

        // Unfinished downloads, one file per download id, apart from the finished tracks
        private const val PARTIAL_FOLDER = ".partial"
        private const val PARTIAL_EXTENSION = "part"

        // Every custom folder ever downloaded to, so partial files left there can still be found
        private const val PREFS_NAME = "NitroPlayerDownloadPaths"
        private const val KEY_CUSTOM_DIRS = "custom_dirs"

        // Not allowed in file names on FAT/exFAT, which SD cards use
        private val UNSAFE_NAME_CHARS = Regex("[\\\\/:*?\"<>|\\x00-\\x1F]")

        @Volatile
        private var instance: DownloadFileManager? = null

        fun getInstance(context: Context): DownloadFileManager =
            instance ?: synchronized(this) {
                instance ?: DownloadFileManager(context.applicationContext).also { instance = it }
            }
    }

    private val privateDownloadsDir: File by lazy {
        File(context.filesDir, PRIVATE_DOWNLOADS_FOLDER).apply {
            if (!exists()) mkdirs()
        }
    }

    private val publicDownloadsDir: File by lazy {
        val publicDir =
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                // On Android 10+, use app-specific external storage
                File(context.getExternalFilesDir(Environment.DIRECTORY_MUSIC), PUBLIC_DOWNLOADS_FOLDER)
            } else {
                // On older versions, use public Downloads directory
                @Suppress("DEPRECATION")
                File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), PUBLIC_DOWNLOADS_FOLDER)
            }
        publicDir.apply {
            if (!exists()) mkdirs()
        }
    }

    private val prefs by lazy { context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE) }

    private fun destinationDir(
        storageLocation: StorageLocation,
        customPath: String?,
    ): File =
        when {
            customPath != null -> File(toFilePath(customPath))
            storageLocation == StorageLocation.PUBLIC -> publicDownloadsDir
            else -> privateDownloadsDir
        }

    private fun toFilePath(path: String): String = if (path.startsWith("file://")) Uri.parse(path).path ?: path else path

    /**
     * Creates the custom download folder if needed.
     * @throws DownloadPathException when it can't be used, rather than saving somewhere else
     */
    fun prepareCustomDir(customPath: String) {
        val dir = File(toFilePath(customPath))
        if (!dir.isAbsolute) {
            throw DownloadPathException(DownloadErrorReason.FILE_NOT_FOUND, "customDownloadPath is not an absolute path: $customPath")
        }
        if (isOnMissingVolume(dir)) {
            throw DownloadPathException(DownloadErrorReason.FILE_NOT_FOUND, "The storage for customDownloadPath is not mounted: $dir")
        }
        // Has the system create this app's own folder on every mounted volume, SD cards included
        context.getExternalFilesDirs(null)
        if (!(dir.isDirectory || dir.mkdirs() || dir.isDirectory) || !dir.canWrite()) {
            throw DownloadPathException(DownloadErrorReason.PERMISSION_DENIED, "customDownloadPath is not writable: $dir")
        }
        synchronized(this) {
            val known = customDirs()
            if (dir.path !in known) prefs.edit().putStringSet(KEY_CUSTOM_DIRS, known + dir.path).apply()
        }
    }

    private fun customDirs(): Set<String> = prefs.getStringSet(KEY_CUSTOM_DIRS, null)?.toSet() ?: emptySet()

    /** True for a path on an SD card or USB drive that isn't mounted: its files are away, not deleted. */
    fun isOnMissingVolume(file: File): Boolean {
        if (!file.path.startsWith("/storage/")) return false
        val state = Environment.getExternalStorageState(file)
        return state != Environment.MEDIA_MOUNTED && state != Environment.MEDIA_MOUNTED_READ_ONLY
    }

    fun createDownloadFile(
        trackId: String,
        storageLocation: StorageLocation,
        customPath: String?,
        extension: String = "mp3",
    ): File {
        // Create unique filename based on trackId
        val name = if (customPath != null) portableName(trackId) else trackId
        return File(destinationDir(storageLocation, customPath), "$name.$extension")
    }

    // The hash keeps ids apart that differ only in replaced characters
    private fun portableName(trackId: String): String {
        val safe = UNSAFE_NAME_CHARS.replace(trackId, "_")
        return if (safe == trackId) trackId else "$safe-${Integer.toHexString(trackId.hashCode())}"
    }

    /**
     * The file one download writes and resumes from until it finishes. It is named by download
     * id, so downloads of the same track never share bytes, and it sits in its storage
     * location's folder, so moving it into place is a rename on the same filesystem.
     */
    fun getPartialFile(
        downloadId: String,
        storageLocation: StorageLocation,
        customPath: String?,
    ): File {
        val partialDir = File(destinationDir(storageLocation, customPath), PARTIAL_FOLDER).apply { mkdirs() }
        return File(partialDir, "$downloadId.$PARTIAL_EXTENSION")
    }

    /** Moves a finished download into place as the track's file, replacing any older copy. */
    fun commitPartialFile(
        partialFile: File,
        destination: File,
    ) {
        if (!partialFile.renameTo(destination)) {
            throw IOException("Could not move ${partialFile.name} to ${destination.name}")
        }
    }

    /** Deletes the download's partial file, wherever it was being saved. */
    fun deletePartialFiles(downloadId: String) {
        partialParentDirs().forEach { File(File(it, PARTIAL_FOLDER), "$downloadId.$PARTIAL_EXTENSION").delete() }
    }

    // The library's own folders. Custom ones are left out: they may hold files that aren't ours.
    private fun downloadDirs(): List<File> = listOf(privateDownloadsDir, publicDownloadsDir)

    private fun partialParentDirs(): List<File> = downloadDirs() + customDirs().map(::File)

    private fun partialFiles(): List<File> =
        partialParentDirs().flatMap { dir ->
            File(dir, PARTIAL_FOLDER).listFiles()?.filter { it.isFile && isPartialName(it) } ?: emptyList()
        }

    private fun isPartialName(file: File): Boolean =
        file.extension == PARTIAL_EXTENSION && runCatching { UUID.fromString(file.nameWithoutExtension) }.isSuccess

    // Finished tracks in the library's own folders: the partial folder is skipped
    private fun trackFiles(): List<File> =
        downloadDirs().flatMap { dir ->
            dir.listFiles()?.filter { it.isFile } ?: emptyList()
        }

    fun deleteFile(path: String) {
        try {
            val file = File(path)
            if (file.exists()) {
                file.delete()
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    fun getFileSize(path: String): Long =
        try {
            File(path).length()
        } catch (e: Exception) {
            0L
        }

    /** Free and total space are those of the volume that new downloads go to. */
    fun getStorageInfo(customPath: String?): DownloadStorageInfo {
        var totalDownloadedSize = 0L
        var trackCount = 0

        trackFiles().forEach { file ->
            totalDownloadedSize += file.length()
            trackCount++
        }

        // Custom folders can hold other files, so only recorded downloads count there
        val database = DownloadDatabase.getInstance(context)
        val ownDirs = downloadDirs()
        database.getAllDownloadedTracks().map { File(it.localPath) }.filter { it.parentFile !in ownDirs }.forEach { file ->
            totalDownloadedSize += file.length()
            trackCount++
        }

        val stat = statFs(customPath)
        val availableSpace = stat?.availableBytes ?: 0L
        val totalSpace = stat?.totalBytes ?: 0L

        // Get playlist count from database
        val playlistCount = database.getAllDownloadedPlaylists().size

        return DownloadStorageInfo(
            totalDownloadedSize = totalDownloadedSize.toDouble(),
            trackCount = trackCount.toDouble(),
            playlistCount = playlistCount.toDouble(),
            availableSpace = availableSpace.toDouble(),
            totalSpace = totalSpace.toDouble(),
        )
    }

    // Null when the custom folder's volume isn't mounted
    private fun statFs(customPath: String?): StatFs? {
        val dir = customPath?.let { File(toFilePath(it)) }?.takeIf { it.isAbsolute } ?: context.filesDir
        if (isOnMissingVolume(dir)) return null
        // The folder is only created by the first download
        val existing = generateSequence(dir) { it.parentFile }.firstOrNull { it.exists() } ?: return null
        return runCatching { StatFs(existing.path) }.getOrNull()
    }

    fun cleanupOrphanedFiles(validTrackIds: Set<String>): Long {
        var bytesFreed = 0L
        trackFiles().forEach { file ->
            if (file.nameWithoutExtension !in validTrackIds) {
                bytesFreed += file.length()
                file.delete()
            }
        }
        return bytesFreed
    }

    /**
     * Deletes the partial files of downloads that are over. [liveDownloadIds] names the
     * downloads that may still write or resume theirs; it is asked only after the files are
     * listed, so a download that starts meanwhile can't lose a file it just created.
     */
    fun cleanupStalePartialFiles(liveDownloadIds: () -> Set<String>?): Long {
        val partials = partialFiles()
        if (partials.isEmpty()) return 0L
        val live = liveDownloadIds() ?: return 0L
        var bytesFreed = 0L
        partials.filter { it.nameWithoutExtension !in live }.forEach { file ->
            bytesFreed += file.length()
            file.delete()
        }
        return bytesFreed
    }
}
