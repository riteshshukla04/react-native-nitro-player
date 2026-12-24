import { Platform } from 'nitro-ui-core'

export { Platform }

/** App states React Native reports; NitroUI 0.6 reports none, so `AppState` never calls its listeners. */
type AppStateStatus = 'active' | 'background' | 'inactive'

/** The subset of React Native's AppState nitro-player-core uses. */
export const AppState = {
  addEventListener(
    _type: 'change',
    _listener: (state: AppStateStatus) => void
  ): { remove: () => void } {
    return { remove: () => {} }
  },
}
