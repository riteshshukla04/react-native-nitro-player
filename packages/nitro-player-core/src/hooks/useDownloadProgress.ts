import { useEffect, useState, useRef, useCallback, useMemo } from 'react'
import { DownloadManager } from '../../../src/platform/objects'
import { downloadCallbackManager } from './downloadCallbackManager'
import type { DownloadProgress } from '../types/DownloadTypes'

export interface UseDownloadProgressOptions {
  /** Track specific track ID(s) */
  trackIds?: string[]
  /** Track specific download ID(s) */
  downloadIds?: string[]
  /** Only track active downloads */
  activeOnly?: boolean
}

export interface UseDownloadProgressResult {
  /** Map of trackId to DownloadProgress */
  progressMap: Map<string, DownloadProgress>
  /** Array of all tracked progress */
  progressList: DownloadProgress[]
  /** Overall progress for tracked downloads (0-1) */
  overallProgress: number
  /** Whether any download is in progress */
  isDownloading: boolean
  /** Get progress for a specific track */
  getProgress: (trackId: string) => DownloadProgress | undefined
}

/**
 * Hook for tracking download progress
 */
export function useDownloadProgress(
  options: UseDownloadProgressOptions = {}
): UseDownloadProgressResult {
  const { trackIds, downloadIds, activeOnly = false } = options
  const [progressMap, setProgressMap] = useState<Map<string, DownloadProgress>>(
    new Map()
  )
  const isMounted = useRef(true)

  // Content keys: callers pass inline arrays, so identity-based deps would
  // resubscribe (and re-fetch over the bridge) on every parent render
  const trackIdsKey = JSON.stringify(trackIds ?? [])
  const downloadIdsKey = JSON.stringify(downloadIds ?? [])

  const shouldTrack = useCallback(
    (progress: DownloadProgress): boolean => {
      const ids: string[] = JSON.parse(trackIdsKey)
      const dlIds: string[] = JSON.parse(downloadIdsKey)
      if (ids.length > 0 && !ids.includes(progress.trackId)) {
        return false
      }
      if (dlIds.length > 0 && !dlIds.includes(progress.downloadId)) {
        return false
      }
      if (activeOnly && progress.state !== 'downloading') {
        return false
      }
      return true
    },
    [trackIdsKey, downloadIdsKey, activeOnly]
  )

  useEffect(() => {
    isMounted.current = true

    // Initialize with current active downloads
    try {
      const activeDownloads = DownloadManager.getActiveDownloads()
      const initialMap = new Map<string, DownloadProgress>()
      activeDownloads.forEach((task) => {
        if (shouldTrack(task.progress)) {
          initialMap.set(task.trackId, task.progress)
        }
      })
      setProgressMap(initialMap)
    } catch (error) {
      console.error('[useDownloadProgress] Error initializing:', error)
    }

    const unsubscribe = downloadCallbackManager.subscribeToProgress(
      (progress) => {
        if (!isMounted.current) return

        const isTerminal =
          progress.state === 'completed' || progress.state === 'cancelled'

        if (isTerminal) {
          // Always clean up terminal downloads from the map regardless of activeOnly,
          // otherwise completed downloads are never removed when activeOnly=true
          setProgressMap((prev) => {
            if (!prev.has(progress.trackId)) return prev
            const next = new Map(prev)
            next.delete(progress.trackId)
            return next
          })
          return
        }

        if (!shouldTrack(progress)) return

        setProgressMap((prev) => {
          const next = new Map(prev)
          next.set(progress.trackId, progress)
          return next
        })
      }
    )

    return () => {
      isMounted.current = false
      unsubscribe()
    }
  }, [shouldTrack])

  const { progressList, overallProgress, isDownloading } = useMemo(() => {
    const list = Array.from(progressMap.values())
    return {
      progressList: list,
      overallProgress:
        list.length > 0
          ? list.reduce((sum, p) => sum + p.progress, 0) / list.length
          : 0,
      isDownloading: list.some((p) => p.state === 'downloading'),
    }
  }, [progressMap])
  const getProgress = useCallback(
    (trackId: string) => progressMap.get(trackId),
    [progressMap]
  )

  return {
    progressMap,
    progressList,
    overallProgress,
    isDownloading,
    getProgress,
  }
}
