/**
 * The current Google Cast connection state.
 *
 * - `no_devices_available`: No Cast devices are discoverable on the network.
 *   The Cast button is typically hidden in this state.
 * - `not_connected`: Cast devices are available but none is connected.
 * - `connecting`: A session is being established with a device.
 * - `connected`: A session is active and playback is routed to the device.
 */
export type CastState =
  | 'no_devices_available'
  | 'not_connected'
  | 'connecting'
  | 'connected'
