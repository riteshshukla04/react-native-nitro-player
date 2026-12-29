# nitro-ui-player

The audio player for [NitroUI](https://www.npmjs.com/package/nitro-ui-cli) apps: playlists, a temporary queue, downloads, an equalizer, Google Cast, Android Auto and CarPlay. It is built from the same player as [react-native-nitro-player](https://www.npmjs.com/package/react-native-nitro-player), with the same JavaScript API and hooks.

It needs NitroUI 0.6 or later, on Nitro Modules 1.0 (`nitro-core` `1.0.0-alpha.nightly.137.gd4793c40b8b8`, the version NitroUI pins).

## Installation

Add the package to the app's `dependencies` and install:

```sh
bun add nitro-ui-player
```

`nitro-ui prepare` (run by `bun install`, `bun run ios` and `bun run android`) finds the package through its `nitro.json`, generates its bindings and links its Swift and Kotlin sources into the app.

### iOS

Add the `audio` background mode to the app's `Info.plist` so playback continues in the background and on the lock screen:

```xml
<key>UIBackgroundModes</key>
<array>
  <string>audio</string>
</array>
```

### Android

NitroUI compiles the package's Kotlin into its runtime library and applies `android/nitro-ui.gradle` for its dependencies and resources, but it does not merge a package's `AndroidManifest.xml`. Add these entries to the app's `android/app/src/main/AndroidManifest.xml` (declare `xmlns:tools="http://schemas.android.com/tools"` on `<manifest>`):

```xml
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />
<uses-feature android:name="android.hardware.audio.output" android:required="false" />
<queries>
  <provider
    android:name="androidx.car.app.connection.provider"
    android:authorities="androidx.car.app.connection"
    tools:ignore="MissingClass" />
</queries>

<application>
  <meta-data
    android:name="com.google.android.gms.cast.framework.OPTIONS_PROVIDER_CLASS_NAME"
    android:value="com.margelo.nitro.nitroplayer.media.NitroCastOptionsProvider" />
  <service
    android:name="com.margelo.nitro.nitroplayer.media.NitroPlayerPlaybackService"
    android:foregroundServiceType="mediaPlayback"
    android:exported="true">
    <intent-filter>
      <action android:name="androidx.media3.session.MediaSessionService" />
    </intent-filter>
    <intent-filter>
      <action android:name="android.media.action.MEDIA_PLAY_FROM_SEARCH" />
      <category android:name="android.intent.category.DEFAULT" />
    </intent-filter>
  </service>
  <service
    android:name="androidx.work.impl.foreground.SystemForegroundService"
    android:foregroundServiceType="dataSync"
    android:exported="false"
    tools:node="merge" />
</application>
```

## Usage

The API matches react-native-nitro-player; see its [documentation](https://nitroplayer.riteshshukla.in/).

```tsx
import { PlayerQueue, TrackPlayer, useNowPlaying } from 'nitro-ui-player'

await TrackPlayer.configure({ showInNotification: true })
const playlistId = await PlayerQueue.createPlaylist('Favorites')
await PlayerQueue.addTracksToPlaylist(playlistId, tracks)
await PlayerQueue.loadPlaylist(playlistId, 0)
await TrackPlayer.play()
```

The repository's `apps/nitro-ui-example` is a NitroUI app that plays a playlist with these APIs.

## Differences from react-native-nitro-player

- **`TrackItem.extraPayload`** is `Record<string, AnyJSON>` from `nitro-core`: Nitro 1.0 replaced `AnyMap` with `AnyJSON`. Plain objects of strings, numbers, booleans, arrays and nested objects work as before.
- **`CastButton`** is drawn with NitroUI views and takes `layout`, `style` and `onPress` instead of React Native's `Pressable` props.
- **Google Cast on iOS** is inactive: the Google Cast SDK ships only as a CocoaPod, and NitroUI builds iOS packages with Swift Package Manager. Without the SDK, `Cast` reports `no_devices_available` and the Cast code compiles to no-ops, as it does in react-native-nitro-player when the pod is missing. Cast works on Android.
- **JavaScript runs only with the NitroUI Activity or window.** React Native can start its runtime when a car or a media controller starts the app, and keeps JS timers running in the background with a headless task. NitroUI has no equivalent, so lazy track URLs (`onTracksNeedUpdate`), Android Auto `onLoadChildren`/`onSearch` and CarPlay template loaders are only answered while the app's JS runtime is alive. On iOS, a CarPlay cold start shows the last saved root but cannot run JS until the phone app opens.
- **App state**: NitroUI reports no foreground or background changes, so `useAudioOutputs` does not read the outputs again when the app returns to the foreground. It still updates when the outputs change.
- **`AndroidAutoMediaLibrary`** (Android) and **`AudioRoutePicker`, `CarPlay`** (iOS) are `null` on the other platform, as before, chosen with `Platform.OS` from `nitro-ui-core`.

## How it is built

The player itself lives in the repository's `packages/nitro-player-core`, which `scripts/sync-core.mjs` copies into this package's `core/` and npm publishes with it. This package adds what is NitroUI's:

- `src/specs`: the Nitro 1.0 specs, and `ios/Hybrid*.swift` and `android/.../Hybrid*.kt`, which implement them on top of the shared managers.
- `src/platform`: the HybridObject instances, NitroUI's `Platform` and `TrackItem` with its `AnyJSON` payload, which the shared hooks and helpers import.
- `ios/platform` and `android/.../NitroPlayerHost.kt`: the application context, strings and debug flag from NitroUI's runtime library, and the `extraPayload` conversion to and from JSON.
- `ios/compat`: Nitro 0.35 names for Nitro 1.0's `Promise` and `RuntimeError` APIs, which the shared Swift calls.
- `Package.swift` and `android/nitro-ui.gradle`, which compile `core/` with the rest.
