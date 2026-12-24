// TrackItem comes from the package nitro-player-core is copied into: its extraPayload type differs
// between Nitro versions, and Nitrogen needs it written out. A relative import, not a package alias,
// because Nitrogen 0.35 resolves no package.json imports.
import type { TrackItem } from '../../../src/platform/TrackItem'
import type { NotificationButtons } from './NotificationButtons'

export type { TrackItem }

export type CurrentPlayingType =
  | 'playlist'
  | 'up-next'
  | 'play-next'
  | 'not-playing'
export interface Playlist {
  id: string
  name: string
  description?: string | null
  artwork?: string | null
  tracks: TrackItem[]
}

export type QueueOperation = 'add' | 'remove' | 'clear' | 'update'

export interface ShufflePlaylistOptions {
  /** Move the playing track to index 0 and shuffle the rest behind it (default: true). */
  keepCurrentTrackFirst?: boolean
}

export type TrackPlayerState = 'playing' | 'paused' | 'stopped' | 'buffering'

export type Reason = 'user_action' | 'skip' | 'end' | 'error' | 'repeat'

export interface PlayerState {
  currentTrack: TrackItem | null
  currentPosition: number
  totalDuration: number
  currentState: TrackPlayerState
  currentPlaylistId: string | null
  currentIndex: number
  currentPlayingType: CurrentPlayingType
}

/** In-stream metadata emitted while a stream plays (ICY/Shoutcast StreamTitle, ID3 frames) */
export interface TimedMetadata {
  title?: string
  /** Split out of `title` when the stream sends only `"Artist - Title"` */
  artist?: string
  album?: string
  /**
   * ICY `StreamUrl` / ID3 webpage frame. Radio providers commonly put the
   * current track's artwork URL here (Live365, StreamGuys), but some send a
   * station or artist page instead — check the value before treating it as art.
   */
  url?: string
  /** Artwork URL the stream tagged as artwork, when it sends one explicitly */
  artworkUrl?: string
}

/**
 * How Android reacts when another app takes audio focus.
 * - 'pause': pause for any interruption and resume after it (default, today's behaviour)
 * - 'duck': keep playing at a reduced volume through transient interruptions
 * - 'ignore': never react to audio focus at all
 * iOS ignores this option.
 */
export type AndroidAudioFocusMode = 'pause' | 'duck' | 'ignore'

export interface PlayerConfig {
  androidAutoEnabled?: boolean
  carPlayEnabled?: boolean
  showInNotification?: boolean
  /**
   * Fixed interval, in seconds, for remote skip-forward controls (default: 15)
   */
  remoteSkipForwardInterval?: number
  /**
   * Fixed interval, in seconds, for remote skip-backward controls (default: 15)
   */
  remoteSkipBackwardInterval?: number
  /**
   * iOS only, ignored on Android: the lock screen, Control Center and CarPlay side buttons skip by the remote skip intervals instead of changing track,
   * and so do the next/previous commands from headphones, car buttons and Siri (default: false). On a live stream they still change track.
   */
  preferRemoteSkipIntervals?: boolean
  /**
   * Android only, ignored on iOS: show the skip-interval buttons in the notification, Android Auto
   * and WearOS (default: true). Either way they're left out for a live stream or any item that
   * can't seek. On iOS, `preferRemoteSkipIntervals` decides.
   */
  androidShowRemoteSkipButtons?: boolean
  /**
   * Number of upcoming tracks to preload URLs for (default: 5)
   * Higher values = more proactive loading, but more network requests
   */
  lookaheadCount?: number

  androidNotificationIcon?: string

  /** How Android reacts when another app takes audio focus (default: 'pause'). */
  androidAudioFocus?: AndroidAudioFocusMode

  /**
   * Android only, ignored on iOS: swiping the app away from recent apps pauses playback and removes
   * the notification, even while playing (default: false, which keeps playing). The queue is kept.
   * It's not applied while casting or while Android Auto is connected. Saved on the device, so it also
   * applies when the service runs without JS; the first configure() of each launch sets it.
   */
  androidStopOnTaskRemoved?: boolean

  /**
   * Extra buttons in the notification, lock screen, Android Auto and CarPlay. Replaces the
   * previous buttons; leave it out to keep them. Rejects an unknown icon or a repeated id or command.
   */
  notificationButtons?: NotificationButtons
}
