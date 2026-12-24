# Contributing

## Repository layout

| Folder | What it holds |
|---|---|
| `packages/nitro-player-core/` | The player every framework package shares: the Swift and Kotlin player and the TypeScript types, hooks and helpers. It is not published on its own; see its [README](packages/nitro-player-core/README.md). |
| `packages/react-native-nitro-player/` | The React Native package: its Nitro Modules specs and Hybrid objects, how it reaches React Native, and its build files. |
| `packages/nitro-ui-player/` | The NitroUI package: its Nitro 1.0 specs and Hybrid objects, how it reaches NitroUI, `Package.swift` and `nitro-ui.gradle`. |
| `apps/example/` | The React Native example app and its harness tests. |
| `apps/nitro-ui-example/` | The NitroUI example app. |
| `docs/` | The documentation site. |

`bun install` copies `packages/nitro-player-core` into a read-only `core/` folder inside each framework package, `packages/react-native-nitro-player/core` and `packages/nitro-ui-player/core`, which builds and publishes it. After editing the core, run `bun run sync-core`, or keep `bun run sync-core --watch` running next to Metro. Edit `packages/nitro-player-core`, never the copies.

The repository has two bun workspaces. The root one holds `packages/react-native-nitro-player` and `apps/example`. `apps/nitro-ui-example` is the root of the other, with `packages/nitro-ui-player` as a member, because NitroUI pins React 19.3 while the React Native example uses 19.2: two React copies in one workspace would break the NitroUI app. Run `bun install` in `apps/nitro-ui-example` too; it also copies the core.

When you change a Hybrid object or a spec in one framework package, make the same change in the other. They differ only in Nitro's API: Nitro Modules 0.35 for React Native, Nitro 1.0 for NitroUI.

## Common commands

```sh
bun install            # install, and copy the core into the packages
bun run sync-core      # copy the core again after editing it
bun run specs          # regenerate react-native-nitro-player's Nitro bindings
bun run typecheck:core # type-check nitro-player-core in place
bun run lint

cd apps/nitro-ui-example && bun install            # the NitroUI workspace
bun --cwd packages/nitro-ui-player run specs         # regenerate nitro-ui-player's Nitro bindings
bun --cwd apps/nitro-ui-example run ios              # or android
```

## Releasing

Run the **Release package** workflow from the Actions tab. Choose the package, `react-native-nitro-player`, `nitro-ui-player` or `both`, and the release type. Each package has its own version, tag (`v1.2.3` and `nitro-ui-player-v1.2.3`) and GitHub release. The version bump and changelog of `nitro-ui-player` count only the commits that touch `packages/nitro-ui-player`, `packages/nitro-player-core` or `apps/nitro-ui-example`. Those of `react-native-nitro-player` count every commit except the ones that touch only `packages/nitro-ui-player` and `apps/nitro-ui-example`. With `both`, React Native is released first, then NitroUI from the commit that release pushed.
