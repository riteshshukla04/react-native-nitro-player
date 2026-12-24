# nitro-player-core

The player every framework package shares: the Swift and Kotlin player (queue, playback, downloads, the equalizer, Google Cast, CarPlay, Android Auto and the notification controls), and the TypeScript types, hooks and helpers. It is not published on its own.

`scripts/sync-core.mjs` copies this folder into `core/` inside each framework package, `packages/react-native-nitro-player/core` and `packages/nitro-ui-player/core`, which builds and publishes it as part of that package. `bun install` runs the copy. After editing a file here, run `bun run sync-core`, or keep `bun run sync-core --watch` running next to Metro or the NitroUI dev server. Edit the files here, never the copies: the copies are read-only, and each sync replaces the ones whose source changed.

The Hybrid objects stay in the framework packages, because Nitrogen generates different spec signatures for React Native (Nitro Modules 0.35) and NitroUI (Nitro 1.0). They call into the shared managers here, such as `TrackPlayerCore`, `PlaylistManager` and `DownloadManagerCore`. The shared code reaches what else differs through names each framework package provides:

| Language | Provided by the framework package | Used for |
|---|---|---|
| Swift | `NitroPlayerHost.startJavaScriptIfNeeded()` | Running JS when CarPlay starts the app without its phone UI |
| Swift | `typealias ExtraPayload`, with `fromJSON(_:)` and `toDictionary()` | Saving and restoring `TrackItem.extraPayload` |
| Kotlin | `com.margelo.nitro.nitroplayer.NitroPlayerHost`: `applicationContext`, `currentActivity`, `isDebugBuild`, `Strings`, `prepareNitro()`, `startJsRuntimeIfNeeded(context)`, `updateJsKeepAlive(context, wanted)` | The application context, logging, notification strings, starting JS for the car and keeping it running |
| Kotlin | `com.margelo.nitro.nitroplayer.storage`: `JSONObject.toExtraPayload()` and `toPayloadMap()` on the payload | Saving and restoring `TrackItem.extraPayload` |
| TypeScript | `src/platform/objects` | The HybridObjects the hooks and helpers call |
| TypeScript | `src/platform/runtime` | `Platform` and `AppState` |
| TypeScript | `src/platform/TrackItem` | `TrackItem`, whose `extraPayload` type differs between Nitro versions and is written out for Nitrogen |

The TypeScript imports them as `../../../src/platform/...`, which inside a `core/` copy is the framework package's own `src/platform`. They are relative imports, not package import aliases, because Nitrogen 0.35 resolves no package.json imports and the specs read the shared types. `tsconfig.json` here resolves them against react-native-nitro-player with `rootDirs`, so editors and `bun run typecheck:core` type-check this folder in place.

A framework package also:

- compiles `core/ios` into its Swift module,
- adds `core/android/src/main/java`, the `core/android/src/cast` or `core/android/src/nocast` source set and `core/android/src/main/res` to its Android build,
- uses the `nitroplayer` namespace and the `NitroPlayer` module name, which the generated type names the shared code uses assume,
- declares the services, permissions and Cast options provider the player needs in an Android manifest.
