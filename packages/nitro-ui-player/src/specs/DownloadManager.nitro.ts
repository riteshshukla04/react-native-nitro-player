import { Android, iOS, type HybridObject } from 'nitro-core'
import type { TrackItem } from '../../core/src/types/PlayerQueue'
import type {
  DownloadConfig,
  DownloadTask,
  DownloadProgress,
  DownloadedTrack,
  DownloadedPlaylist,
  DownloadState,
  DownloadStorageInfo,
  DownloadQueueStatus,
  DownloadError,
  PlaybackSource,
} from '../../core/src/types/DownloadTypes'

export * from '#nitro/DownloadManager'

@iOS({ language: 'swift', implementation: { className: 'HybridDownloadManager' } })
@Android({
  language: 'kotlin',
  implementation: { className: 'HybridDownloadManager' },
})
export declare class DownloadManager extends HybridObject {
  public constructor()

  /**
   * Configure the download manager
   */
  configure(config: DownloadConfig): void

  /**
   * Get current configuration
   */
  getConfig(): DownloadConfig

  /**
   * Download a single track
   * @returns downloadId for tracking
   */
  downloadTrack(track: TrackItem, playlistId?: string): Promise<string>

  // =====================================
  // PLAYLIST DOWNLOADS
  // =====================================

  /**
   * Download an entire playlist
   * @returns downloadId array for each track
   */
  downloadPlaylist(playlistId: string, tracks: TrackItem[]): Promise<string[]>
  /**
   * Pause a download
   */
  pauseDownload(downloadId: string): Promise<void>

  /**
   * Resume a paused download
   */
  resumeDownload(downloadId: string): Promise<void>

  /**
   * Cancel a download
   */
  cancelDownload(downloadId: string): Promise<void>

  /**
   * Retry a failed download
   */
  retryDownload(downloadId: string): Promise<void>

  /**
   * Pause all downloads
   */
  pauseAllDownloads(): Promise<void>

  /**
   * Resume all paused downloads
   */
  resumeAllDownloads(): Promise<void>

  /**
   * Cancel all downloads
   */
  cancelAllDownloads(): Promise<void>
  /**
   * Get download task by ID
   */
  getDownloadTask(downloadId: string): DownloadTask | null

  /**
   * Get all active download tasks
   */
  getActiveDownloads(): DownloadTask[]

  /**
   * Get download queue status
   */
  getQueueStatus(): DownloadQueueStatus

  /**
   * Check if a track is currently downloading
   */
  isDownloading(trackId: string): boolean

  /**
   * Get download state for a track
   */
  getDownloadState(trackId: string): DownloadState | null

  /**
   * Check if a track is downloaded
   */
  isTrackDownloaded(trackId: string): Promise<boolean>

  /**
   * Check if a playlist is fully downloaded
   */
  isPlaylistDownloaded(playlistId: string): Promise<boolean>

  /**
   * Check if a playlist is partially downloaded
   */
  isPlaylistPartiallyDownloaded(playlistId: string): Promise<boolean>

  /**
   * Get downloaded track by track ID
   */
  getDownloadedTrack(trackId: string): Promise<DownloadedTrack | null>

  /**
   * Get all downloaded tracks
   */
  getAllDownloadedTracks(): Promise<DownloadedTrack[]>

  /**
   * Get downloaded playlist by playlist ID
   */
  getDownloadedPlaylist(playlistId: string): Promise<DownloadedPlaylist | null>

  /**
   * Get all downloaded playlists
   */
  getAllDownloadedPlaylists(): Promise<DownloadedPlaylist[]>

  /**
   * Get local file path for a downloaded track
   */
  getLocalPath(trackId: string): Promise<string | null>

  /**
   * Delete a downloaded track
   */
  deleteDownloadedTrack(trackId: string): Promise<void>

  /**
   * Delete a downloaded playlist (all its tracks)
   */
  deleteDownloadedPlaylist(playlistId: string): Promise<void>

  /**
   * Delete all downloaded content
   */
  deleteAllDownloads(): Promise<void>
  /**
   * Get storage information
   */
  getStorageInfo(): Promise<DownloadStorageInfo>

  /**
   * Sync downloads - validates all downloads and removes orphaned records
   * Call this to clean up after manual file deletion
   * @returns number of orphaned records that were cleaned up
   */
  syncDownloads(): Promise<number>
  /**
   * Set playback source preference
   */
  setPlaybackSourcePreference(preference: PlaybackSource): void

  /**
   * Get current playback source preference
   */
  getPlaybackSourcePreference(): PlaybackSource

  /**
   * Get the effective URL for a track (local or network based on preference)
   */
  getEffectiveUrl(track: TrackItem): Promise<string>

  /**
   * Called when download progress updates
   */
  onDownloadProgress(callback: (progress: DownloadProgress) => void): void

  /**
   * Called when download state changes
   */
  onDownloadStateChange(
    callback: (
      downloadId: string,
      trackId: string,
      state: DownloadState,
      error?: DownloadError
    ) => void
  ): void

  /**
   * Called when a download completes
   */
  onDownloadComplete(callback: (downloadedTrack: DownloadedTrack) => void): void
}
