import { useEffect, useState, useRef, useCallback } from 'react'
import { TrackPlayer } from '../../../src/platform/objects'
import { callbackManager } from './callbackManager'
import type { PlayerState } from '../types/PlayerQueue'

const DEFAULT_STATE: PlayerState = {
  currentTrack: null,
  currentPosition: 0,
  totalDuration: 0,
  currentState: 'stopped',
  currentPlaylistId: null,
  currentIndex: -1,
  currentPlayingType: 'not-playing',
}

/**
 * Hook to get the current player state (same as TrackPlayer.getState())
 *
 * This hook provides all player state information including:
 * - Current track
 * - Current position and duration
 * - Playback state (playing, paused, stopped)
 * - Current playlist ID
 * - Current track index
 *
 * The hook uses native callbacks for immediate updates when state changes.
 * Multiple components can use this hook simultaneously.
 *
 * @returns PlayerState object with all current player information
 *
 * @example
 * ```tsx
 * function PlayerComponent() {
 *   const state = useNowPlaying()
 *
 *   return (
 *     <View>
 *       {state.currentTrack && (
 *         <Text>Now Playing: {state.currentTrack.title}</Text>
 *       )}
 *       <Text>Position: {state.currentPosition} / {state.totalDuration}</Text>
 *       <Text>State: {state.currentState}</Text>
 *       <Text>Playlist: {state.currentPlaylistId || 'None'}</Text>
 *       <Text>Index: {state.currentIndex}</Text>
 *     </View>
 *   )
 * }
 * ```
 */
export function useNowPlaying(): PlayerState {
  const [state, setState] = useState<PlayerState>(DEFAULT_STATE)
  const isMounted = useRef(true)
  // Once pushed events carry position, an async getState() snapshot must not
  // overwrite it — a slow snapshot resolving after newer ticks jumped the
  // progress bar backward on play/pause/track transitions.
  const eventsOwnPosition = useRef(false)
  const fetchScheduled = useRef(false)

  const fetchFullState = useCallback(async () => {
    if (!isMounted.current) return

    try {
      const newState = await TrackPlayer.getState()
      if (isMounted.current) {
        setState((prev) =>
          eventsOwnPosition.current
            ? {
                ...newState,
                currentPosition: prev.currentPosition,
                totalDuration: prev.totalDuration,
              }
            : newState
        )
      }
    } catch (error) {
      console.error('[useNowPlaying] Error updating player state:', error)
    }
  }, [])

  // Coalesces the track-change + playback-state burst that fires on one
  // transition into a single getState() round trip
  const requestFullState = useCallback(() => {
    if (fetchScheduled.current) return
    fetchScheduled.current = true
    queueMicrotask(() => {
      fetchScheduled.current = false
      fetchFullState()
    })
  }, [fetchFullState])

  // Initialize with current state
  useEffect(() => {
    isMounted.current = true
    fetchFullState()

    return () => {
      isMounted.current = false
    }
  }, [fetchFullState])

  // Subscribe to track changes — full refresh; the new track's position comes
  // from the snapshot, so release event ownership until ticks resume
  useEffect(() => {
    return callbackManager.subscribeToTrackChange(() => {
      eventsOwnPosition.current = false
      requestFullState()
    })
  }, [requestFullState])

  // Subscribe to playback state changes — full refresh
  useEffect(() => {
    return callbackManager.subscribeToPlaybackState(() => {
      requestFullState()
    })
  }, [requestFullState])

  // Subscribe to progress changes — lightweight position/duration update.
  // Bail out when neither value changed at whole-second resolution: the native tick
  // is sub-second, and a new state object on every tick re-renders every consumer.
  useEffect(() => {
    return callbackManager.subscribeToPlaybackProgressChange(
      (currentPosition, totalDuration) => {
        if (!isMounted.current) return
        eventsOwnPosition.current = true
        setState((prev) => {
          if (
            Math.floor(prev.currentPosition) === Math.floor(currentPosition) &&
            prev.totalDuration === totalDuration
          ) {
            return prev
          }
          return { ...prev, currentPosition, totalDuration }
        })
      }
    )
  }, [])

  // Subscribe to seek events — lightweight position/duration update
  useEffect(() => {
    return callbackManager.subscribeToSeek((currentPosition, totalDuration) => {
      if (!isMounted.current) return
      eventsOwnPosition.current = true
      setState((prev) => ({ ...prev, currentPosition, totalDuration }))
    })
  }, [])

  return state
}
