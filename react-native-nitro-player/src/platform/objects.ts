// The HybridObjects, created once. nitro-player-core's hooks and helpers import them from here.

import { NitroModules } from 'react-native-nitro-modules'
import { AppRegistry, Platform } from 'react-native'
import type {
  PlayerQueue as PlayerQueueType,
  TrackPlayer as TrackPlayerType,
} from '../specs/TrackPlayer.nitro'
import type { AndroidAutoMediaLibrary as AndroidAutoMediaLibraryType } from '../specs/AndroidAutoMediaLibrary.nitro'
import type { AudioDevices as AudioDevicesType } from '../specs/AudioDevices.nitro'
import type { AudioRoutePicker as AudioRoutePickerType } from '../specs/AudioRoutePicker.nitro'
import type { CarPlay as CarPlayType } from '../specs/CarPlay.nitro'
import type { Cast as CastType } from '../specs/Cast.nitro'
import type { DownloadManager as DownloadManagerType } from '../specs/DownloadManager.nitro'
import type { Equalizer as EqualizerType } from '../specs/Equalizer.nitro'

// Native runs this while it needs JS without a resumed activity (car, screen off): it keeps JS timers ticking
if (Platform.OS === 'android') {
  AppRegistry.registerHeadlessTask(
    'NitroPlayerKeepAlive',
    () => () => new Promise<void>(() => {})
  )
}

export const PlayerQueue =
  NitroModules.createHybridObject<PlayerQueueType>('PlayerQueue')
export const TrackPlayer =
  NitroModules.createHybridObject<TrackPlayerType>('TrackPlayer')

// Android-only: Android Auto Media Library
export const AndroidAutoMediaLibrary =
  Platform.OS === 'android'
    ? NitroModules.createHybridObject<AndroidAutoMediaLibraryType>(
        'AndroidAutoMediaLibrary'
      )
    : null

// Audio devices: the current outputs on iOS + Android; listing and selecting devices on Android
export const AudioDevices =
  NitroModules.createHybridObject<AudioDevicesType>('AudioDevices')

// iOS-only: Audio Route Picker
export const AudioRoutePicker =
  Platform.OS === 'ios'
    ? NitroModules.createHybridObject<AudioRoutePickerType>('AudioRoutePicker')
    : null

// iOS-only: CarPlay templates (use CarPlayHelper)
export const CarPlay =
  Platform.OS === 'ios'
    ? NitroModules.createHybridObject<CarPlayType>('CarPlay')
    : null

// Google Cast (iOS + Android)
export const Cast = NitroModules.createHybridObject<CastType>('Cast')

// Download Manager
export const DownloadManager =
  NitroModules.createHybridObject<DownloadManagerType>('DownloadManager')

// Equalizer
export const Equalizer =
  NitroModules.createHybridObject<EqualizerType>('Equalizer')
