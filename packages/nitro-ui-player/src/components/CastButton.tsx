import { useEffect, useMemo, useRef, type ReactNode } from 'react'
import {
  TapGestureRecognizer,
  View,
  type ColorValue,
  type SharedViewProps,
} from 'nitro-ui-renderer'
import { Cast } from '../platform/objects'
import { useCastState } from '../../core/src/hooks/useCastState'
import type { CastState } from '../../core/src/types/CastState'

export interface CastButtonProps {
  /** Icon size in points. Defaults to `24`. */
  size?: number
  /** Glyph color when not connected. Defaults to `#000000`. */
  color?: ColorValue
  /** Glyph color while connecting / connected. Defaults to `#1E88E5`. */
  activeColor?: ColorValue
  /** Layout of the tappable container. */
  layout?: SharedViewProps['layout']
  /** Style of the tappable container. */
  style?: SharedViewProps['style']
  /**
   * Hide the button entirely when no Cast devices are available on the network,
   * matching standard platform Cast-button behaviour. Defaults to `true`.
   */
  hideWhenNoDevices?: boolean
  /**
   * Render a custom icon instead of the built-in Cast glyph. Receives the live
   * connection state so you can theme it yourself.
   */
  renderIcon?: (info: {
    state: CastState
    isCasting: boolean
    size: number
    color: ColorValue
  }) => ReactNode
  /** Replaces the default press handling, which opens the system Cast picker. */
  onPress?: () => void
}

/**
 * A ready-to-use Google Cast button.
 *
 * Reflects the live connection state, hides itself when no devices are available
 * (configurable), and presents the native Cast dialog on press. For full control
 * over the icon, pass `renderIcon`; for custom press handling, pass `onPress`
 * (the default opens the system Cast picker).
 *
 * @example
 * ```tsx
 * import { CastButton } from 'nitro-ui-player'
 *
 * <CastButton size={28} activeColor="#1DB954" />
 * ```
 */
export function CastButton({
  size = 24,
  color = '#000000',
  activeColor = '#1E88E5',
  hideWhenNoDevices = true,
  renderIcon,
  onPress,
  layout,
  style,
}: CastButtonProps): ReactNode {
  const { state, isCasting } = useCastState()
  const onPressRef = useRef(onPress)
  onPressRef.current = onPress

  const tap = useMemo(() => {
    const recognizer = new TapGestureRecognizer()
    recognizer.onTap = () => {
      const handler = onPressRef.current
      if (handler) {
        handler()
        return
      }
      try {
        Cast.showCastPicker()
      } catch (error) {
        console.error('[CastButton] Failed to present cast picker:', error)
      }
    }
    return recognizer
  }, [])
  useEffect(() => () => tap.dispose(), [tap])

  if (hideWhenNoDevices && state === 'no_devices_available') {
    return null
  }

  const active = state === 'connected' || state === 'connecting'
  const glyphColor = active ? activeColor : color

  return (
    <View layout={layout} style={style} gestureRecognizers={[tap]}>
      {renderIcon ? (
        renderIcon({ state, isCasting, size, color: glyphColor })
      ) : (
        <CastGlyph size={size} color={glyphColor} />
      )}
    </View>
  )
}

/**
 * Dependency-free rendition of the standard Cast glyph: a rounded "screen"
 * rectangle (with its bottom-left corner open) and a broadcast signal — a dot
 * and two concentric arcs — radiating from the bottom-left. Drawn purely with
 * `View`s so the library stays dependency-free.
 */
function CastGlyph({
  size,
  color,
}: {
  size: number
  color: ColorValue
}): ReactNode {
  const stroke = Math.max(1.5, Math.round(size / 13))
  const inset = Math.round(size * 0.14)
  const dotSize = stroke * 1.5
  // Origin of the broadcast signal — the screen's bottom-left corner.
  const cx = inset + stroke / 2
  const cy = size - inset - stroke / 2
  // Leave the screen's bottom-left corner open so the signal reads clearly.
  const gap = size * 0.46
  const edge = { background: color, cornerRadius: stroke }

  return (
    <View layout={{ width: size, height: size }}>
      {/* Top edge */}
      <View
        layout={{
          position: 'absolute',
          left: inset,
          top: inset,
          right: inset,
          height: stroke,
        }}
        style={edge}
      />
      {/* Right edge */}
      <View
        layout={{
          position: 'absolute',
          top: inset,
          bottom: inset,
          right: inset,
          width: stroke,
        }}
        style={edge}
      />
      {/* Bottom edge (stops short of the bottom-left corner) */}
      <View
        layout={{
          position: 'absolute',
          left: inset + gap,
          bottom: inset,
          right: inset,
          height: stroke,
        }}
        style={edge}
      />
      {/* Left edge (stops short of the bottom-left corner) */}
      <View
        layout={{
          position: 'absolute',
          left: inset,
          top: inset,
          height: size - 2 * inset - gap,
          width: stroke,
        }}
        style={edge}
      />
      {/* Two concentric broadcast arcs radiating from the corner dot */}
      <RippleArc
        cx={cx}
        cy={cy}
        radius={size * 0.2}
        stroke={stroke}
        color={color}
      />
      <RippleArc
        cx={cx}
        cy={cy}
        radius={size * 0.34}
        stroke={stroke}
        color={color}
      />
      {/* Broadcast dot */}
      <View
        layout={{
          position: 'absolute',
          left: cx - dotSize / 2,
          top: cy - dotSize / 2,
          width: dotSize,
          height: dotSize,
        }}
        style={{ background: color, cornerRadius: dotSize / 2 }}
      />
    </View>
  )
}

/**
 * A quarter-circle arc (the up-right quadrant) centered at (cx, cy): a ring
 * clipped by a container that covers only that quadrant.
 */
function RippleArc({
  cx,
  cy,
  radius,
  stroke,
  color,
}: {
  cx: number
  cy: number
  radius: number
  stroke: number
  color: ColorValue
}): ReactNode {
  return (
    <View
      layout={{
        position: 'absolute',
        left: cx,
        top: cy - radius,
        width: radius,
        height: radius,
        overflow: 'hidden',
      }}
    >
      <View
        layout={{
          position: 'absolute',
          left: -radius,
          top: 0,
          width: radius * 2,
          height: radius * 2,
          borderWidth: stroke,
        }}
        style={{ borderColor: color, cornerRadius: radius }}
      />
    </View>
  )
}
