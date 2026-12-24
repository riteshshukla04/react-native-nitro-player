// The HybridObjects, created once. nitro-player-core's hooks and helpers import them from here.
import { Platform } from 'nitro-ui-core'
import { AndroidAutoMediaLibrary as AndroidAutoMediaLibraryClass } from '../specs/AndroidAutoMediaLibrary.nitro'
import { AudioDevices as AudioDevicesClass } from '../specs/AudioDevices.nitro'
import { AudioRoutePicker as AudioRoutePickerClass } from '../specs/AudioRoutePicker.nitro'
import { CarPlay as CarPlayClass } from '../specs/CarPlay.nitro'
import { Cast as CastClass } from '../specs/Cast.nitro'
import { DownloadManager as DownloadManagerClass } from '../specs/DownloadManager.nitro'
import { Equalizer as EqualizerClass } from '../specs/Equalizer.nitro'
import { PlayerQueue as PlayerQueueClass } from '../specs/PlayerQueue.nitro'
import { TrackPlayer as TrackPlayerClass } from '../specs/TrackPlayer.nitro'

export const PlayerQueue = new PlayerQueueClass()
export const TrackPlayer = new TrackPlayerClass()

// Android-only: Android Auto Media Library
export const AndroidAutoMediaLibrary =
  Platform.OS === 'android' ? new AndroidAutoMediaLibraryClass() : null

// Audio devices: the current outputs on iOS + Android; listing and selecting devices on Android
export const AudioDevices = new AudioDevicesClass()

// iOS-only: Audio Route Picker
export const AudioRoutePicker =
  Platform.OS === 'ios' ? new AudioRoutePickerClass() : null

// iOS-only: CarPlay templates (use CarPlayHelper)
export const CarPlay = Platform.OS === 'ios' ? new CarPlayClass() : null

// Google Cast (iOS + Android)
export const Cast = new CastClass()

// Download Manager
export const DownloadManager = new DownloadManagerClass()

// Equalizer
export const Equalizer = new EqualizerClass()
