import type { AnyJSON } from 'nitro-core'

/** A track the player can queue, play, download and show in the car. */
export interface TrackItem {
  id: string
  title: string
  artist: string
  album: string
  duration: number
  url: string
  artwork?: string | null
  /** Your own data for the track, such as `headers` for an authenticated stream. Saved with playlists and downloads. */
  extraPayload?: Record<string, AnyJSON>
}
