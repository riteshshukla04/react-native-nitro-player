import { Android, iOS, type HybridObject } from 'nitro-core'
import type {
  QueueOperation,
  TrackItem,
  Playlist,
  ShufflePlaylistOptions,
} from '../../core/src/types/PlayerQueue'

export * from '#nitro/PlayerQueue'

@iOS({ language: 'swift', implementation: { className: 'HybridPlayerQueue' } })
@Android({
  language: 'kotlin',
  implementation: { className: 'HybridPlayerQueue' },
})
export declare class PlayerQueue extends HybridObject {
  public constructor()

  // Playlist management
  createPlaylist(
    name: string,
    description?: string,
    artwork?: string
  ): Promise<string>
  deletePlaylist(playlistId: string): Promise<void>
  updatePlaylist(
    playlistId: string,
    name?: string,
    description?: string,
    artwork?: string
  ): Promise<void>
  getPlaylist(playlistId: string): Playlist | null
  getAllPlaylists(): Playlist[]

  // Track management within playlists
  addTrackToPlaylist(
    playlistId: string,
    track: TrackItem,
    index?: number
  ): Promise<void>
  addTracksToPlaylist(
    playlistId: string,
    tracks: TrackItem[],
    index?: number
  ): Promise<void>
  removeTrackFromPlaylist(playlistId: string, trackId: string): Promise<void>
  reorderTrackInPlaylist(
    playlistId: string,
    trackId: string,
    newIndex: number
  ): Promise<void>
  /** One native pass. Unknown ids are skipped; rejects only if the playlist does not exist. */
  removeTracksFromPlaylist(
    playlistId: string,
    trackIds: string[]
  ): Promise<void>
  /** Fisher-Yates shuffle of the stored playlist, persisted. Never interrupts the playing item. */
  shufflePlaylist(
    playlistId: string,
    options?: ShufflePlaylistOptions
  ): Promise<void>

  // Playback control
  loadPlaylist(playlistId: string, index?: number): Promise<void>
  getCurrentPlaylistId(): string | null

  // Events
  onPlaylistsChanged(
    callback: (playlists: Playlist[], operation?: QueueOperation) => void
  ): void
  onPlaylistChanged(
    callback: (
      playlistId: string,
      playlist: Playlist,
      operation?: QueueOperation
    ) => void
  ): void
}
