# Contributing

## Repository layout

| Folder | What it holds |
|---|---|
| `nitro-player-core/` | The player every framework package shares: the Swift and Kotlin player and the TypeScript types, hooks and helpers. It is not published on its own; see its [README](nitro-player-core/README.md). |
| `react-native-nitro-player/` | The React Native package: its Nitro Modules specs and Hybrid objects, how it reaches React Native, and its build files. |
| `example/` | The React Native example app and its harness tests. |
| `nitro-ui/nitro-ui-player/` | The NitroUI package: its Nitro 1.0 specs and Hybrid objects, how it reaches NitroUI, `Package.swift` and `nitro-ui.gradle`. |
| `nitro-ui/example/` | The NitroUI example app. |
| `docs/` | The documentation site. |

`bun install` copies `nitro-player-core` into a read-only `core/` folder inside each framework package, `react-native-nitro-player/core` and `nitro-ui/nitro-ui-player/core`, which builds and publishes it. After editing the core, run `bun run sync-core`, or keep `bun run sync-core --watch` running next to Metro. Edit `nitro-player-core`, never the copies.

`nitro-ui/` is a bun workspace of its own, because NitroUI pins React 19.3 while the React Native example uses 19.2: two React copies in one workspace would break the NitroUI app. Run `bun install` in `nitro-ui/` too; it also copies the core.

When you change a Hybrid object or a spec in one framework package, make the same change in the other. They differ only in Nitro's API: Nitro Modules 0.35 for React Native, Nitro 1.0 for NitroUI.

## Common commands

```sh
bun install            # install, and copy the core into the packages
bun run sync-core      # copy the core again after editing it
bun run specs          # regenerate react-native-nitro-player's Nitro bindings
bun run typecheck:core # type-check nitro-player-core in place
bun run lint

cd nitro-ui && bun install                    # the NitroUI workspace
bun --cwd nitro-ui/nitro-ui-player run specs  # regenerate nitro-ui-player's Nitro bindings
bun --cwd nitro-ui/example run ios            # or android
```
