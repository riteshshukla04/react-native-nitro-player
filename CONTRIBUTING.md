# Contributing

## Repository layout

| Folder | What it holds |
|---|---|
| `nitro-player-core/` | The player every framework package shares: the Swift and Kotlin player and the TypeScript types, hooks and helpers. It is not published on its own; see its [README](nitro-player-core/README.md). |
| `react-native-nitro-player/` | The React Native package: its Nitro Modules specs and Hybrid objects, how it reaches React Native, and its build files. |
| `example/` | The React Native example app and its harness tests. |
| `docs/` | The documentation site. |

`bun install` copies `nitro-player-core` into a read-only `core/` folder inside each framework package, such as `react-native-nitro-player/core`, which builds and publishes it. After editing the core, run `bun run sync-core`, or keep `bun run sync-core --watch` running next to Metro. Edit `nitro-player-core`, never the copies.

## Common commands

```sh
bun install            # install, and copy the core into the packages
bun run sync-core      # copy the core again after editing it
bun run specs          # regenerate react-native-nitro-player's Nitro bindings
bun run typecheck:core # type-check nitro-player-core in place
bun run lint
```
