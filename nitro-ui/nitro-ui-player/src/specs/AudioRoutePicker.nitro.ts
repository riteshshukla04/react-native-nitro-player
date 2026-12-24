import { iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/AudioRoutePicker'

@iOS({ language: 'swift', implementation: { className: 'HybridAudioRoutePicker' } })
export declare class AudioRoutePicker extends HybridObject {
  public constructor()

  /**
   * Show the audio route picker view (iOS only)
   * This presents a native AVRoutePickerView for selecting audio output devices like AirPlay
   */
  showRoutePicker(): void
}
