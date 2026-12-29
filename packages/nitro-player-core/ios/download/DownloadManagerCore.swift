//
//  DownloadManagerCore.swift
//  NitroPlayer
//
//  Created by Ritesh Shukla on 2026-01-23..
//

import Foundation
import NitroModules
import UIKit

/// Core download manager using URLSession background transfers
final class DownloadManagerCore: NSObject {

  // MARK: - Singleton

  static let shared = DownloadManagerCore()

  // MARK: - Constants

  private static let backgroundSessionIdentifier = "com.nitroplayer.backgroundDownloads"
  // Legacy UserDefaults keys (migration only)
  private static let legacyTrackMetadataKey = "NitroPlayerTrackMetadata"
  private static let legacyPlaylistAssociationsKey = "NitroPlayerPlaylistAssociations"

  // MARK: - Properties

  private var config: DownloadConfig = DownloadConfig(
    storageLocation: .private,
    maxConcurrentDownloads: 3,
    autoRetry: true,
    maxRetryAttempts: 3,
    backgroundDownloadsEnabled: true,
    downloadArtwork: true,
    customDownloadPath: nil,
    wifiOnlyDownloads: false
  )

  private var playbackSourcePreference: PlaybackSource = .auto

  private lazy var backgroundSession: URLSession = {
    let configuration = URLSessionConfiguration.background(
      withIdentifier: Self.backgroundSessionIdentifier)
    configuration.isDiscretionary = false
    configuration.sessionSendsLaunchEvents = true
    configuration.allowsCellularAccess = !(config.wifiOnlyDownloads ?? false)
    return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
  }()

  /// Active download tasks mapped by downloadId
  private var activeTasks: [String: URLSessionDownloadTask] = [:]

  /// Download task metadata mapped by downloadId
  private var taskMetadata: [String: DownloadTaskMetadata] = [:]

  /// Track metadata for downloads (trackId -> TrackItem)
  private var trackMetadata: [String: TrackItem] = [:]

  /// Playlist associations (downloadId -> playlistId)
  private var playlistAssociations: [String: String] = [:]

  /// Cached parsed (downloadId, trackId) tuples per task description to avoid repeated string splitting
  private var parsedDescriptionCache: [String: (downloadId: String, trackId: String)] = [:]

  /// Queued downloads whose task iOS started, cancelled to hold them, keyed by task identifier
  private struct RequeuedTask {
    var resumeData: Data?
    var resumeDataDelivered = false
    var cancelled = false
  }
  private var requeuedTasks: [Int: RequeuedTask] = [:]

  /// Background completion handler from AppDelegate
  var backgroundCompletionHandler: (() -> Void)?

  // MARK: - Callbacks

  // Keyed so HybridDownloadManager.deinit can remove its registrations instead
  // of leaking closures into dead JS runtimes across reloads
  private var progressCallbacks: [(UUID, (DownloadProgress) -> Void)] = []
  private var stateChangeCallbacks: [(UUID, (String, String, DownloadState, DownloadError?) -> Void)] = []
  private var completeCallbacks: [(UUID, (DownloadedTrack) -> Void)] = []

  // MARK: - Thread Safety

  private let queue = DispatchQueue(
    label: "com.nitroplayer.downloadManager", attributes: .concurrent)

  // MARK: - Initialization

  private override init() {
    super.init()
    // Load persisted metadata first (before restoring downloads)
    loadPersistedMetadata()
    // Restore any pending downloads
    restorePendingDownloads()
    observeAppLifecycle()
  }

  // MARK: - Configuration

  func configure(_ config: DownloadConfig) {
    queue.async(flags: .barrier) {
      self.config = config

      // Update session configuration if needed
      if let wifiOnly = config.wifiOnlyDownloads {
        // Note: We can't change session config after creation
        // User needs to restart app for this to take effect
      }
    }
  }

  func getConfig() -> DownloadConfig {
    return queue.sync { config }
  }

  // MARK: - Download Operations

  func downloadTrack(track: TrackItem, playlistId: String?) -> String {
    let downloadId = UUID().uuidString

    queue.async(flags: .barrier) {
      // Store track metadata
      self.trackMetadata[track.id] = track

      // Store playlist association if provided
      if let playlistId = playlistId {
        self.playlistAssociations[downloadId] = playlistId
      }

      // Persist metadata (survives app restart)
      self.savePersistedMetadata()

      // Create download task
      guard let url = URL(string: track.url) else {
        self.notifyStateChange(
          downloadId: downloadId, trackId: track.id, state: .failed,
          error: DownloadError(
            code: "INVALID_URL",
            message: "Invalid track URL: \(track.url)",
            reason: .invalidUrl,
            isRetryable: false
          ))
        return
      }

      let task = self.backgroundSession.downloadTask(with: url)
      task.taskDescription = "\(downloadId)|\(track.id)"

      self.activeTasks[downloadId] = task
      self.taskMetadata[downloadId] = DownloadTaskMetadata(
        downloadId: downloadId,
        trackId: track.id,
        playlistId: playlistId,
        state: .pending,
        createdAt: Date().timeIntervalSince1970,
        retryCount: 0
      )

      // Respect max concurrent downloads
      if self.hasFreeDownloadSlot() {
        task.resume()
        self.taskMetadata[downloadId]?.state = .downloading
        self.taskMetadata[downloadId]?.startedAt = Date().timeIntervalSince1970
      }

      self.notifyStateChange(
        downloadId: downloadId, trackId: track.id,
        state: self.taskMetadata[downloadId]?.state ?? .pending, error: nil)
    }

    return downloadId
  }

  func downloadPlaylist(playlistId: String, tracks: [TrackItem]) -> [String] {
    var downloadIds: [String] = []

    for track in tracks {
      let downloadId = downloadTrack(track: track, playlistId: playlistId)
      downloadIds.append(downloadId)
    }

    return downloadIds
  }

  // MARK: - Download Control

  func pauseDownload(downloadId: String) {
    queue.async(flags: .barrier) {
      self._pauseDownloadUnsafe(downloadId: downloadId)
      // Pausing may free a slot for a pending download
      self.startNextPendingDownload()
    }
  }

  func resumeDownload(downloadId: String) {
    queue.async(flags: .barrier) {
      self._resumeDownloadUnsafe(downloadId: downloadId)
    }
  }

  func cancelDownload(downloadId: String) {
    queue.async(flags: .barrier) {
      self._cancelDownloadUnsafe(downloadId: downloadId)
      // Cancelling may free a slot for a pending download
      self.startNextPendingDownload()
    }
  }

  func retryDownload(downloadId: String) {
    queue.async(flags: .barrier) {
      self._retryDownloadUnsafe(downloadId: downloadId)
    }
  }

  private func _retryDownloadUnsafe(downloadId: String) {
    // Only a stopped download is retried; a pending or running one already has its task.
    // The retry restarts from the track URL, so leave the download untouched without one.
    guard let metadata = self.taskMetadata[downloadId],
      metadata.state == .failed || metadata.state == .paused,
      let track = self.trackMetadata[metadata.trackId],
      URL(string: track.url) != nil
    else { return }
    self.taskMetadata[downloadId]?.retryCount += 1
    self.taskMetadata[downloadId]?.error = nil
    // A retry starts over, so resume from a fresh request rather than the saved data
    self.taskMetadata[downloadId]?.resumeData = nil
    self._resumeDownloadUnsafe(downloadId: downloadId)
  }

  private func _pauseDownloadUnsafe(downloadId: String) {
    guard let task = self.activeTasks[downloadId] else { return }
    task.cancel(byProducingResumeData: { resumeData in
      // Runs on the URLSession delegate queue — hop back for the shared dict
      self.queue.async(flags: .barrier) {
        // Keep it only for the task it came from, which a resume or retry may have replaced
        // by now. Skip nil so pausing the same task again can't wipe data already saved.
        guard let resumeData, self.activeTasks[downloadId] === task else { return }
        self.taskMetadata[downloadId]?.resumeData = resumeData
      }
    })
    self.taskMetadata[downloadId]?.state = .paused
    if let trackId = self.taskMetadata[downloadId]?.trackId {
      self.notifyStateChange(downloadId: downloadId, trackId: trackId, state: .paused, error: nil)
    }
  }

  private func _resumeDownloadUnsafe(downloadId: String) {
    // Only a stopped download resumes; a pending or running one already has its task
    guard let metadata = self.taskMetadata[downloadId],
      metadata.state == .paused || metadata.state == .failed
    else { return }
    var task: URLSessionDownloadTask
    if let resumeData = metadata.resumeData {
      task = self.backgroundSession.downloadTask(withResumeData: resumeData)
    } else if let track = self.trackMetadata[metadata.trackId],
      let url = URL(string: track.url)
    {
      task = self.backgroundSession.downloadTask(with: url)
    } else {
      return
    }
    task.taskDescription = "\(downloadId)|\(metadata.trackId)"
    self.activeTasks[downloadId] = task
    self.taskMetadata[downloadId]?.resumeData = nil

    // With every slot taken, wait in the queue like a new download
    guard self.hasFreeDownloadSlot() else {
      self.taskMetadata[downloadId]?.state = .pending
      self.notifyStateChange(
        downloadId: downloadId, trackId: metadata.trackId, state: .pending, error: nil)
      return
    }

    self.taskMetadata[downloadId]?.state = .downloading
    task.resume()
    self.notifyStateChange(
      downloadId: downloadId, trackId: metadata.trackId, state: .downloading, error: nil)
  }

  private func _cancelDownloadUnsafe(downloadId: String) {
    guard let task = self.activeTasks[downloadId] else { return }
    task.cancel()
    if let trackId = self.taskMetadata[downloadId]?.trackId {
      self.taskMetadata[downloadId]?.state = .cancelled
      self.notifyStateChange(downloadId: downloadId, trackId: trackId, state: .cancelled, error: nil)
      // Clean up persisted metadata
      self.cleanupPersistedMetadata(trackId: trackId, downloadId: downloadId)
    }
    self.activeTasks.removeValue(forKey: downloadId)
    self.taskMetadata.removeValue(forKey: downloadId)
  }

  func pauseAllDownloads() {
    queue.async(flags: .barrier) {
      for downloadId in self.activeTasks.keys {
        self._pauseDownloadUnsafe(downloadId: downloadId)
      }
    }
  }

  func resumeAllDownloads() {
    queue.async(flags: .barrier) {
      for downloadId in self.taskMetadata.keys where self.taskMetadata[downloadId]?.state == .paused
      {
        self._resumeDownloadUnsafe(downloadId: downloadId)
      }
    }
  }

  func cancelAllDownloads() {
    queue.async(flags: .barrier) {
      for downloadId in self.activeTasks.keys {
        self._cancelDownloadUnsafe(downloadId: downloadId)
      }
    }
  }

  // MARK: - Download Status

  func getDownloadTask(downloadId: String) -> DownloadTask? {
    return queue.sync {
      guard let metadata = taskMetadata[downloadId] else { return nil }
      return metadata.toDownloadTask()
    }
  }

  func getActiveDownloads() -> [DownloadTask] {
    return queue.sync {
      return taskMetadata.values
        .filter { $0.state == .downloading || $0.state == .pending || $0.state == .paused }
        .map { $0.toDownloadTask() }
    }
  }

  func getQueueStatus() -> DownloadQueueStatus {
    return queue.sync {
      var pendingCount = 0
      var activeCount = 0
      var failedCount = 0
      var totalBytes = 0.0
      var downloadedBytes = 0.0

      for m in taskMetadata.values {
        switch m.state {
        case .pending: pendingCount += 1
        case .downloading: activeCount += 1
        case .failed: failedCount += 1
        default: break
        }
        totalBytes += m.totalBytes ?? 0
        downloadedBytes += m.bytesDownloaded
      }

      let completedCount = DownloadDatabase.shared.getAllDownloadedTracks().count

      return DownloadQueueStatus(
        pendingCount: Double(pendingCount),
        activeCount: Double(activeCount),
        completedCount: Double(completedCount),
        failedCount: Double(failedCount),
        totalBytesToDownload: totalBytes,
        totalBytesDownloaded: downloadedBytes,
        overallProgress: totalBytes > 0 ? downloadedBytes / totalBytes : 0
      )
    }
  }

  func isDownloading(trackId: String) -> Bool {
    return queue.sync {
      return taskMetadata.values.contains { $0.trackId == trackId && $0.state == .downloading }
    }
  }

  func getDownloadState(trackId: String) -> DownloadState? {
    return queue.sync {
      if let metadata = taskMetadata.values.first(where: { $0.trackId == trackId }) {
        return metadata.state
      }
      if DownloadDatabase.shared.getDownloadedTrack(trackId: trackId) != nil {
        return .completed
      }
      return nil
    }
  }

  // MARK: - Downloaded Content Queries

  func isTrackDownloaded(trackId: String) -> Bool {
    return DownloadDatabase.shared.isTrackDownloaded(trackId: trackId)
  }

  func isPlaylistDownloaded(playlistId: String) -> Bool {
    return DownloadDatabase.shared.isPlaylistDownloaded(playlistId: playlistId)
  }

  func isPlaylistPartiallyDownloaded(playlistId: String) -> Bool {
    return DownloadDatabase.shared.isPlaylistPartiallyDownloaded(playlistId: playlistId)
  }

  func getDownloadedTrack(trackId: String) -> DownloadedTrack? {
    return DownloadDatabase.shared.getDownloadedTrack(trackId: trackId)
  }

  func getAllDownloadedTracks() -> [DownloadedTrack] {
    return DownloadDatabase.shared.getAllDownloadedTracks()
  }

  func getDownloadedPlaylist(playlistId: String) -> DownloadedPlaylist? {
    return DownloadDatabase.shared.getDownloadedPlaylist(playlistId: playlistId)
  }

  func getAllDownloadedPlaylists() -> [DownloadedPlaylist] {
    return DownloadDatabase.shared.getAllDownloadedPlaylists()
  }

  func getLocalPath(trackId: String) -> String? {
    NitroPlayerLogger.log("DownloadManagerCore", "🔍 getLocalPath() called for trackId: \(trackId)")
    if let downloadedTrack = DownloadDatabase.shared.getDownloadedTrack(trackId: trackId) {
      NitroPlayerLogger.log("DownloadManagerCore", "   ✅ Found downloaded track, localPath: \(downloadedTrack.localPath)")
      return downloadedTrack.localPath
    } else {
      NitroPlayerLogger.log("DownloadManagerCore", "   ❌ No downloaded track found for trackId: \(trackId)")
      return nil
    }
  }

  // MARK: - Deletion

  func deleteDownloadedTrack(trackId: String) {
    DownloadDatabase.shared.deleteDownloadedTrack(trackId: trackId)
  }

  func deleteDownloadedPlaylist(playlistId: String) {
    DownloadDatabase.shared.deleteDownloadedPlaylist(playlistId: playlistId)
  }

  func deleteAllDownloads() {
    DownloadDatabase.shared.deleteAllDownloads()
  }

  // MARK: - Storage

  func getStorageInfo() -> DownloadStorageInfo {
    return DownloadFileManager.shared.getStorageInfo()
  }

  /// Validates all downloads and cleans up orphaned records (files that were manually deleted)
  func syncDownloads() -> Int {
    let removedFromDb = DownloadDatabase.shared.syncDownloads()
    let bytesFreed = DownloadFileManager.shared.cleanupOrphanedFiles()
      NitroPlayerLogger.log("DownloadManagerCore", "🔄 syncDownloads completed - removed \(removedFromDb) orphaned records, freed \(bytesFreed) bytes")
    return removedFromDb
  }

  // MARK: - Playback Source Preference

  func setPlaybackSourcePreference(_ preference: PlaybackSource) {
    queue.async(flags: .barrier) {
      self.playbackSourcePreference = preference
    }
  }

  func getPlaybackSourcePreference() -> PlaybackSource {
    return queue.sync { playbackSourcePreference }
  }

  func getEffectiveUrl(track: TrackItem) -> String {
    let preference = getPlaybackSourcePreference()
    NitroPlayerLogger.log("DownloadManagerCore", "🔍 getEffectiveUrl() for track: \(track.id)")
    NitroPlayerLogger.log("DownloadManagerCore", "   Playback preference: \(preference)")

    switch preference {
    case .network:
      NitroPlayerLogger.log("DownloadManagerCore", "   → Using network URL (preference=network)")
      return track.url
    case .download:
      if let localPath = getLocalPath(trackId: track.id) {
        NitroPlayerLogger.log("DownloadManagerCore", "   → Using local path: \(localPath)")
        return localPath
      } else {
        NitroPlayerLogger.log("DownloadManagerCore", "   → Local path not found, falling back to network URL")
        return track.url
      }
    case .auto:
      if let localPath = getLocalPath(trackId: track.id) {
        NitroPlayerLogger.log("DownloadManagerCore", "   → Using local path: \(localPath)")
        return localPath
      } else {
        NitroPlayerLogger.log("DownloadManagerCore", "   → Local path not found, using network URL")
        return track.url
      }
    }
  }

  // MARK: - Callbacks

  @discardableResult
  func addProgressCallback(_ callback: @escaping (DownloadProgress) -> Void) -> UUID {
    let id = UUID()
    queue.async(flags: .barrier) {
      self.progressCallbacks.append((id, callback))
    }
    return id
  }

  func removeProgressCallback(id: UUID) {
    queue.async(flags: .barrier) {
      self.progressCallbacks.removeAll { $0.0 == id }
    }
  }

  @discardableResult
  func addStateChangeCallback(
    _ callback: @escaping (String, String, DownloadState, DownloadError?) -> Void
  ) -> UUID {
    let id = UUID()
    queue.async(flags: .barrier) {
      self.stateChangeCallbacks.append((id, callback))
    }
    return id
  }

  func removeStateChangeCallback(id: UUID) {
    queue.async(flags: .barrier) {
      self.stateChangeCallbacks.removeAll { $0.0 == id }
    }
  }

  @discardableResult
  func addCompleteCallback(_ callback: @escaping (DownloadedTrack) -> Void) -> UUID {
    let id = UUID()
    queue.async(flags: .barrier) {
      self.completeCallbacks.append((id, callback))
    }
    return id
  }

  func removeCompleteCallback(id: UUID) {
    queue.async(flags: .barrier) {
      self.completeCallbacks.removeAll { $0.0 == id }
    }
  }

  // MARK: - Private Helpers

  private func restorePendingDownloads() {
    backgroundSession.getTasksWithCompletionHandler { [weak self] _, _, downloadTasks in
      for task in downloadTasks {
        guard let description = task.taskDescription else { continue }
        let parts = description.split(separator: "|")
        guard parts.count == 2 else { continue }

        let downloadId = String(parts[0])
        let trackId = String(parts[1])

        self?.queue.async(flags: .barrier) {
          self?.activeTasks[downloadId] = task
          if self?.taskMetadata[downloadId] == nil {
            self?.taskMetadata[downloadId] = DownloadTaskMetadata(
              downloadId: downloadId,
              trackId: trackId,
              playlistId: nil,
              state: task.state == .running ? .downloading : .paused,
              createdAt: Date().timeIntervalSince1970,
              retryCount: 0
            )
          }
        }
      }
    }
  }

  // MARK: - Metadata Persistence

  /// Load persisted track metadata and playlist associations (survives app restart)
  private func loadPersistedMetadata() {
    NitroPlayerLogger.log("DownloadManagerCore", "📦 Loading persisted metadata...")

    // 1. Try new JSON file (post-migration)
    if let data = NitroPlayerStorage.read(filename: "download_metadata.json") {
      do {
        if let wrapper = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
          if let tracksObj = wrapper["trackMetadata"] as? [String: Any] {
            let tracksData = try JSONSerialization.data(withJSONObject: tracksObj)
            let records = try JSONDecoder().decode([String: TrackItemRecord].self, from: tracksData)
            for (trackId, record) in records {
              trackMetadata[trackId] = recordToTrackItem(record)
            }
            NitroPlayerLogger.log("DownloadManagerCore", "   ✅ Loaded \(trackMetadata.count) track metadata entries from file")
          }
          if let assocObj = wrapper["playlistAssociations"] as? [String: String] {
            playlistAssociations = assocObj
            NitroPlayerLogger.log("DownloadManagerCore", "   ✅ Loaded \(playlistAssociations.count) playlist associations from file")
          }
        }
      } catch {
        NitroPlayerLogger.log("DownloadManagerCore", "   ❌ Failed to load metadata from file: \(error)")
      }
      return
    }

    // 2. Migrate from UserDefaults (one-time, existing installs)
    var didMigrate = false

    if let data = UserDefaults.standard.data(forKey: Self.legacyTrackMetadataKey) {
      do {
        let records = try JSONDecoder().decode([String: TrackItemRecord].self, from: data)
        for (trackId, record) in records {
          trackMetadata[trackId] = recordToTrackItem(record)
        }
        NitroPlayerLogger.log("DownloadManagerCore", "   ✅ Migrated \(trackMetadata.count) track metadata entries from UserDefaults")
        UserDefaults.standard.removeObject(forKey: Self.legacyTrackMetadataKey)
        didMigrate = true
      } catch {
        NitroPlayerLogger.log("DownloadManagerCore", "   ❌ Failed to migrate track metadata: \(error)")
      }
    } else {
      NitroPlayerLogger.log("DownloadManagerCore", "   ⚠️ No persisted track metadata found")
    }

    if let data = UserDefaults.standard.data(forKey: Self.legacyPlaylistAssociationsKey) {
      do {
        playlistAssociations = try JSONDecoder().decode([String: String].self, from: data)
        NitroPlayerLogger.log("DownloadManagerCore", "   ✅ Migrated \(playlistAssociations.count) playlist associations from UserDefaults")
        UserDefaults.standard.removeObject(forKey: Self.legacyPlaylistAssociationsKey)
        didMigrate = true
      } catch {
        NitroPlayerLogger.log("DownloadManagerCore", "   ❌ Failed to migrate playlist associations: \(error)")
      }
    } else {
      NitroPlayerLogger.log("DownloadManagerCore", "   ⚠️ No persisted playlist associations found")
    }

    if didMigrate {
      savePersistedMetadata()
    }
  }

  /// Persist track metadata and playlist associations to disk
  private func savePersistedMetadata() {
    var records: [String: TrackItemRecord] = [:]
    for (trackId, track) in trackMetadata {
      records[trackId] = trackItemToRecord(track)
    }

    do {
      let tracksData = try JSONEncoder().encode(records)
      let playlistData = try JSONEncoder().encode(playlistAssociations)

      guard let tracksJson = try JSONSerialization.jsonObject(with: tracksData) as? [String: Any],
            let assocJson = try JSONSerialization.jsonObject(with: playlistData) as? [String: Any]
      else { return }

      let wrapper: [String: Any] = [
        "trackMetadata": tracksJson,
        "playlistAssociations": assocJson,
      ]
      let data = try JSONSerialization.data(withJSONObject: wrapper, options: [])
      try NitroPlayerStorage.write(filename: "download_metadata.json", data: data)
    } catch {
      NitroPlayerLogger.log("DownloadManagerCore", "❌ Failed to save metadata: \(error)")
    }
  }

  /// Clean up persisted metadata for completed/cancelled downloads
  private func cleanupPersistedMetadata(trackId: String, downloadId: String) {
    // The track is shared by every download of it. Keep it while another one is still
    // unfinished: a completion without it is never saved, and a retry can't start without it.
    let trackStillNeeded = taskMetadata.contains { id, metadata in
      id != downloadId && metadata.trackId == trackId
        && metadata.state != .completed && metadata.state != .cancelled
    }
    if !trackStillNeeded {
      trackMetadata.removeValue(forKey: trackId)
    }
    playlistAssociations.removeValue(forKey: downloadId)
    savePersistedMetadata()
  }

  private func parseTaskDescription(_ description: String) -> (downloadId: String, trackId: String)? {
    if let cached = parsedDescriptionCache[description] {
      return cached
    }
    let parts = description.split(separator: "|")
    guard parts.count == 2 else { return nil }
    let result = (downloadId: String(parts[0]), trackId: String(parts[1]))
    parsedDescriptionCache[description] = result
    return result
  }

  // MARK: - TrackItem Serialization

  private func trackItemToRecord(_ track: TrackItem) -> TrackItemRecord {
    var artworkString: String? = nil
    if let artwork = track.artwork {
      switch artwork {
      case .first(_):
        artworkString = nil
      case .second(let value):
        artworkString = value
      }
    }

    var extraPayloadDict: [String: Any]? = nil
    if let extraPayload = track.extraPayload {
      extraPayloadDict = extraPayload.toDictionary()
    }

    return TrackItemRecord(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
      url: track.url,
      artwork: artworkString,
      extraPayload: extraPayloadDict
    )
  }

  private func recordToTrackItem(_ record: TrackItemRecord) -> TrackItem {
    let artwork: Variant_NullType_String? = record.artwork.map { .second($0) }

    // Keeps nested objects, arrays, nulls and booleans, e.g. extraPayload.headers
    let extraPayload = record.extraPayload.map { ExtraPayload.fromJSON($0) }

    return TrackItem(
      id: record.id,
      title: record.title,
      artist: record.artist,
      album: record.album,
      duration: record.duration,
      url: record.url,
      artwork: artwork,
      extraPayload: extraPayload
    )
  }

  private func notifyProgress(_ progress: DownloadProgress) {
    let callbacks = self.progressCallbacks
    DispatchQueue.main.async {
      for (_, callback) in callbacks {
        callback(progress)
      }
    }
  }

  private func notifyStateChange(
    downloadId: String, trackId: String, state: DownloadState, error: DownloadError?
  ) {
    let callbacks = self.stateChangeCallbacks
    DispatchQueue.main.async {
      for (_, callback) in callbacks {
        callback(downloadId, trackId, state, error)
      }
    }
  }

  private func notifyComplete(_ downloadedTrack: DownloadedTrack) {
    let callbacks = self.completeCallbacks
    DispatchQueue.main.async {
      for (_, callback) in callbacks {
        callback(downloadedTrack)
      }
    }
  }

  // Counted from our own state, which changes inside the barrier: a task resumed a moment ago
  // may not report `.running` yet. Call on `queue`.
  private func hasFreeDownloadSlot() -> Bool {
    let downloading = taskMetadata.values.filter { $0.state == .downloading }.count
    return downloading < Int(config.maxConcurrentDownloads ?? 3)
  }

  // MARK: - Concurrency limit after the app returns to the foreground

  // A queued download keeps a never-resumed task in the background session. Once the app
  // leaves the foreground, iOS starts those tasks by itself and keeps them running after the
  // app returns, while `task.state` still reads `.suspended` and the download still reads
  // `.pending`. Nothing then holds them back, so every queued download runs at once.
  private func observeAppLifecycle() {
    NotificationCenter.default.addObserver(
      forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil
    ) { [weak self] _ in
      self?.queue.async(flags: .barrier) { self?.enforceConcurrencyLimit() }
    }
  }

  // A queued download whose task iOS may be running. Such a task has so far read `.suspended`,
  // but `.running` is taken too: a queued task we started ourselves is never left `.pending`.
  private func isQueued(_ downloadId: String, _ task: URLSessionDownloadTask) -> Bool {
    return (task.state == .suspended || task.state == .running)
      && taskMetadata[downloadId]?.state == .pending
  }

  // Keeps `maxConcurrentDownloads` transfers going, downloading ones first, then the earliest
  // created. Call on `queue`.
  private func enforceConcurrencyLimit() {
    // Not below 0: prefix and dropFirst trap on a negative count
    let limit = max(0, Int(config.maxConcurrentDownloads ?? 3))
    // Slots are counted from our own state, as in hasFreeDownloadSlot: a task resumed a moment
    // ago may not report `.running` yet. Ordered by download, not by task: a requeued download
    // gets a new task identifier.
    let isDownloading = { (downloadId: String) in
      self.taskMetadata[downloadId]?.state == .downloading
    }
    let createdAt = { (downloadId: String) in self.taskMetadata[downloadId]?.createdAt ?? 0 }
    let inFlight =
      activeTasks
      .filter { isDownloading($0.key) || isQueued($0.key, $0.value) }
      .sorted {
        (isDownloading($0.key) ? 0 : 1, createdAt($0.key))
          < (isDownloading($1.key) ? 0 : 1, createdAt($1.key))
      }
    // The queued ones that fit keep running, and count as downloading from now on
    for (downloadId, task) in inFlight.prefix(limit)
    where taskMetadata[downloadId]?.state == .pending {
      task.resume()
      taskMetadata[downloadId]?.state = .downloading
      taskMetadata[downloadId]?.startedAt = Date().timeIntervalSince1970
      if let trackId = taskMetadata[downloadId]?.trackId {
        notifyStateChange(downloadId: downloadId, trackId: trackId, state: .downloading, error: nil)
      }
    }
    for (downloadId, task) in inFlight.dropFirst(limit) {
      requeue(downloadId: downloadId, task: task)
    }
    startNextPendingDownload()
  }

  // Puts a download back in the queue behind a fresh, never-resumed task, which iOS leaves
  // alone while the app is in the foreground. `suspend()` is no way to hold it: it does nothing
  // on a task iOS started (its local state already reads `.suspended`). And in testing, tasks
  // held by `resume()` then `suspend()` stalled the running download from the same HTTP/2
  // host. The replacement is made once the cancelled task has completed, so a task that
  // finished in the background before the cancel took effect completes as usual instead.
  // Call on `queue`.
  private func requeue(downloadId: String, task: URLSessionDownloadTask) {
    // Already on its way back to the queue: a second cancel would reset its bookkeeping
    guard requeuedTasks[task.taskIdentifier] == nil else { return }
    requeuedTasks[task.taskIdentifier] = RequeuedTask()
    task.cancel(byProducingResumeData: { resumeData in
      self.queue.async(flags: .barrier) {
        guard var requeued = self.requeuedTasks[task.taskIdentifier] else { return }
        requeued.resumeData = requeued.resumeData ?? resumeData
        requeued.resumeDataDelivered = true
        self.requeuedTasks[task.taskIdentifier] = requeued
        self.replaceRequeuedTaskIfDone(downloadId: downloadId, task: task)
      }
    })
    if taskMetadata[downloadId]?.state != .pending {
      taskMetadata[downloadId]?.state = .pending
      if let trackId = taskMetadata[downloadId]?.trackId {
        notifyStateChange(downloadId: downloadId, trackId: trackId, state: .pending, error: nil)
      }
    }
  }

  // Runs once both the resume data and the task's cancellation have arrived. Call on `queue`.
  private func replaceRequeuedTaskIfDone(downloadId: String, task: URLSessionDownloadTask) {
    guard let requeued = requeuedTasks[task.taskIdentifier],
      requeued.resumeDataDelivered, requeued.cancelled
    else { return }
    requeuedTasks.removeValue(forKey: task.taskIdentifier)
    // A cancel or retry in the meantime has dealt with this download already
    guard activeTasks[downloadId] === task, let metadata = taskMetadata[downloadId] else { return }
    // Paused in the meantime: the pause found this task already cancelling, so it got no
    // resume data of its own
    if metadata.state == .paused {
      if let resumeData = requeued.resumeData { taskMetadata[downloadId]?.resumeData = resumeData }
      return
    }
    guard metadata.state == .pending || metadata.state == .downloading else { return }
    let replacement: URLSessionDownloadTask
    if let resumeData = requeued.resumeData {
      replacement = backgroundSession.downloadTask(withResumeData: resumeData)
    } else if let track = trackMetadata[metadata.trackId], let url = URL(string: track.url) {
      replacement = backgroundSession.downloadTask(with: url)
    } else {
      // Nothing to rebuild it from: fail it rather than leave a dead task holding its place
      let error = DownloadError(
        code: "REQUEUE_FAILED", message: "Could not recreate the queued download",
        reason: .unknown, isRetryable: false)
      taskMetadata[downloadId]?.state = .failed
      taskMetadata[downloadId]?.error = error
      notifyStateChange(
        downloadId: downloadId, trackId: metadata.trackId, state: .failed, error: error)
      startNextPendingDownload()
      return
    }
    replacement.taskDescription = task.taskDescription
    activeTasks[downloadId] = replacement
    // A slot freed meanwhile may have started it already
    if metadata.state == .downloading { replacement.resume() }
  }

  private func startNextPendingDownload() {
    queue.async(flags: .barrier) {
      // Oldest first, as on Android: `taskMetadata` is a Dictionary, so its own order is arbitrary
      while self.hasFreeDownloadSlot(),
        let pendingId = self.taskMetadata
          .filter({ $0.value.state == .pending && self.activeTasks[$0.key] != nil })
          .min(by: {
            ($0.value.createdAt, $0.key) < ($1.value.createdAt, $1.key)
          })?.key,
        let task = self.activeTasks[pendingId]
      {
        task.resume()
        self.taskMetadata[pendingId]?.state = .downloading
        self.taskMetadata[pendingId]?.startedAt = Date().timeIntervalSince1970

        if let trackId = self.taskMetadata[pendingId]?.trackId {
          self.notifyStateChange(
            downloadId: pendingId, trackId: trackId, state: .downloading, error: nil)
        }
      }
    }
  }
}

// MARK: - URLSessionDownloadDelegate

extension DownloadManagerCore: URLSessionDownloadDelegate {

  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    NitroPlayerLogger.log("DownloadManagerCore", "🎯 didFinishDownloadingTo called")

    guard let description = downloadTask.taskDescription else {
      NitroPlayerLogger.log("DownloadManagerCore", "❌ No task description")
      return
    }
    guard let parsed = parseTaskDescription(description) else {
      NitroPlayerLogger.log("DownloadManagerCore", "❌ Invalid task description format: \(description)")
      return
    }

    let downloadId = parsed.downloadId
    let trackId = parsed.trackId

      NitroPlayerLogger.log("DownloadManagerCore", "🎯 Processing completion for downloadId=\(downloadId), trackId=\(trackId)")

    // IMPORTANT: Move file SYNCHRONOUSLY - the temp file is deleted after this method returns!
    // Get storage location and original URL from track metadata
    let (storageLocation, originalURL) = queue.sync {
      (self.config.storageLocation ?? .private, self.trackMetadata[trackId]?.url)
    }

    // Get suggested filename and HTTP headers from response
    let suggestedFilename = downloadTask.response?.suggestedFilename
    let httpResponse = downloadTask.response as? HTTPURLResponse

    let destinationPath = DownloadFileManager.shared.saveDownloadedFile(
      from: location,
      trackId: trackId,
      storageLocation: storageLocation,
      originalURL: originalURL,
      suggestedFilename: suggestedFilename,
      httpResponse: httpResponse
    )

    // Now handle the rest asynchronously
    queue.async(flags: .barrier) {
      guard let destinationPath = destinationPath else {
        NitroPlayerLogger.log("DownloadManagerCore", "❌ Failed to save file for trackId=\(trackId)")
        self.taskMetadata[downloadId]?.state = .failed
        self.taskMetadata[downloadId]?.error = DownloadError(
          code: "FILE_MOVE_FAILED",
          message: "Failed to save downloaded file",
          reason: .unknown,
          isRetryable: true
        )
        self.notifyStateChange(
          downloadId: downloadId, trackId: trackId, state: .failed,
          error: self.taskMetadata[downloadId]?.error)
        return
      }

      NitroPlayerLogger.log("DownloadManagerCore", "✅ File saved to \(destinationPath)")

      guard let track = self.trackMetadata[trackId] else {
        NitroPlayerLogger.log("DownloadManagerCore", "❌ No track metadata for trackId=\(trackId)")
        NitroPlayerLogger.log("DownloadManagerCore", "   Available trackIds: \(Array(self.trackMetadata.keys))")

        // Still mark as completed even if we don't have metadata
        self.taskMetadata[downloadId]?.state = .completed
        self.taskMetadata[downloadId]?.completedAt = Date().timeIntervalSince1970
        self.activeTasks.removeValue(forKey: downloadId)
        self.notifyStateChange(
          downloadId: downloadId, trackId: trackId, state: .completed, error: nil)
        self.startNextPendingDownload()
        return
      }

      let playlistId = self.playlistAssociations[downloadId]

      // Get file size
      let fileSize = DownloadFileManager.shared.getFileSize(at: destinationPath)

      // Create downloaded track record
      let downloadedTrack = DownloadedTrack(
        trackId: trackId,
        originalTrack: track,
        localPath: destinationPath,
        localArtworkPath: nil,
        downloadedAt: Date().timeIntervalSince1970,
        fileSize: Double(fileSize),
        storageLocation: storageLocation
      )

      // Save to database
      DownloadDatabase.shared.saveDownloadedTrack(downloadedTrack, playlistId: playlistId)

      NitroPlayerLogger.log("DownloadManagerCore", "✅ Track saved to database")

      // Clean up persisted metadata (no longer needed after completion)
      self.cleanupPersistedMetadata(trackId: trackId, downloadId: downloadId)

      // Update state
      self.taskMetadata[downloadId]?.state = .completed
      self.taskMetadata[downloadId]?.completedAt = Date().timeIntervalSince1970

      // Clean up active task but keep metadata for state queries
      self.activeTasks.removeValue(forKey: downloadId)

      // Notify
      NitroPlayerLogger.log("DownloadManagerCore", "✅ Notifying completion for trackId=\(trackId)")
      self.notifyStateChange(
        downloadId: downloadId, trackId: trackId, state: .completed, error: nil)
      self.notifyComplete(downloadedTrack)

      // Start next download
      self.startNextPendingDownload()
    }
  }

  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard let description = downloadTask.taskDescription,
          let parsed = parseTaskDescription(description) else { return }

    let downloadId = parsed.downloadId
    let trackId = parsed.trackId

    queue.async(flags: .barrier) {
      self.taskMetadata[downloadId]?.bytesDownloaded = Double(totalBytesWritten)
      self.taskMetadata[downloadId]?.totalBytes =
        totalBytesExpectedToWrite > 0 ? Double(totalBytesExpectedToWrite) : nil

      // ~4 Hz per download — didWriteData fires many times per second per task
      // and every emission is a main-queue hop plus a JS event
      let now = Date().timeIntervalSince1970
      if let last = self.taskMetadata[downloadId]?.lastProgressEmitAt, now - last < 0.25 {
        return
      }
      self.taskMetadata[downloadId]?.lastProgressEmitAt = now

      let progress = DownloadProgress(
        trackId: trackId,
        downloadId: downloadId,
        bytesDownloaded: Double(totalBytesWritten),
        totalBytes: Double(totalBytesExpectedToWrite),
        progress: totalBytesExpectedToWrite > 0
          ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0,
        state: .downloading
      )

      self.notifyProgress(progress)
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let downloadTask = task as? URLSessionDownloadTask,
      let description = downloadTask.taskDescription,
      let parsed = parseTaskDescription(description)
    else { return }

    let downloadId = parsed.downloadId
    let trackId = parsed.trackId

    guard let error = error else {
      // Success case handled in didFinishDownloadingTo, also for a requeued task that finished
      // before its cancel took effect
      queue.async(flags: .barrier) { self.requeuedTasks.removeValue(forKey: task.taskIdentifier) }
      return
    }

    queue.async(flags: .barrier) {
      let nsError = error as NSError

      // Check if this is a cancellation
      if nsError.code == NSURLErrorCancelled {
        // Held back by enforceConcurrencyLimit: replace it with a queued task
        if var requeued = self.requeuedTasks[task.taskIdentifier] {
          requeued.cancelled = true
          requeued.resumeData =
            requeued.resumeData ?? (nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data)
          self.requeuedTasks[task.taskIdentifier] = requeued
          self.replaceRequeuedTaskIfDone(downloadId: downloadId, task: downloadTask)
          return
        }
        // Check if we have resume data (pause)
        if self.taskMetadata[downloadId]?.resumeData != nil {
          return  // Already handled in pauseDownload
        }
        // Otherwise it's a cancellation
        return
      }

      // A requeued task that failed before its cancel took effect fails as usual
      self.requeuedTasks.removeValue(forKey: task.taskIdentifier)

      // Determine error reason
      let errorReason: DownloadErrorReason
      switch nsError.code {
      case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
        errorReason = .networkError
      case NSURLErrorTimedOut:
        errorReason = .timeout
      case NSURLErrorFileDoesNotExist:
        errorReason = .fileNotFound
      default:
        errorReason = .unknown
      }

      let downloadError = DownloadError(
        code: String(nsError.code),
        message: error.localizedDescription,
        reason: errorReason,
        isRetryable: errorReason == .networkError || errorReason == .timeout
      )

      self.taskMetadata[downloadId]?.state = .failed
      self.taskMetadata[downloadId]?.error = downloadError

      // Auto-retry if enabled
      if let autoRetry = self.config.autoRetry, autoRetry,
        downloadError.isRetryable,
        let retryCount = self.taskMetadata[downloadId]?.retryCount,
        retryCount < Int(self.config.maxRetryAttempts ?? 3)
      {
        self.queue.asyncAfter(deadline: .now() + 2.0, flags: .barrier) {
          // A pause during the wait wins over the automatic retry
          guard self.taskMetadata[downloadId]?.state == .failed else { return }
          self._retryDownloadUnsafe(downloadId: downloadId)
        }
      } else {
        self.notifyStateChange(
          downloadId: downloadId, trackId: trackId, state: .failed, error: downloadError)
      }

      // Start next download
      self.startNextPendingDownload()
    }
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    DispatchQueue.main.async {
      self.backgroundCompletionHandler?()
      self.backgroundCompletionHandler = nil
    }
  }
}

// MARK: - Download Task Metadata

private struct DownloadTaskMetadata {
  let downloadId: String
  let trackId: String
  let playlistId: String?
  var state: DownloadState
  let createdAt: Double
  var startedAt: Double?
  var completedAt: Double?
  var retryCount: Int
  var resumeData: Data?
  var bytesDownloaded: Double = 0
  var totalBytes: Double?
  var error: DownloadError?
  var lastProgressEmitAt: TimeInterval = 0

  func toDownloadTask() -> DownloadTask {
    let progress = DownloadProgress(
      trackId: trackId,
      downloadId: downloadId,
      bytesDownloaded: bytesDownloaded,
      totalBytes: totalBytes ?? 0,
      progress: totalBytes != nil && totalBytes! > 0 ? bytesDownloaded / totalBytes! : 0,
      state: state
    )

    return DownloadTask(
      downloadId: downloadId,
      trackId: trackId,
      playlistId: playlistId.map { Variant_NullType_String.second($0) },
      state: state,
      progress: progress,
      createdAt: createdAt,
      startedAt: startedAt.map { Variant_NullType_Double.second($0) },
      completedAt: completedAt.map { Variant_NullType_Double.second($0) },
      error: error.map { Variant_NullType_DownloadError.second($0) },
      retryCount: Double(retryCount)
    )
  }
}

// MARK: - Track Item Record (for persistence)

private struct TrackItemRecord: Codable {
  let id: String
  let title: String
  let artist: String
  let album: String
  let duration: Double
  let url: String
  let artwork: String?
  let extraPayload: [String: Any]?

  enum CodingKeys: String, CodingKey {
    case id, title, artist, album, duration, url, artwork, extraPayload
  }

  // Manual encoding to handle [String: Any]
  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(title, forKey: .title)
    try container.encode(artist, forKey: .artist)
    try container.encode(album, forKey: .album)
    try container.encode(duration, forKey: .duration)
    try container.encode(url, forKey: .url)
    try container.encodeIfPresent(artwork, forKey: .artwork)

    if let extraPayload = extraPayload {
      let jsonData = try JSONSerialization.data(withJSONObject: extraPayload)
      if let jsonString = String(data: jsonData, encoding: .utf8) {
        try container.encode(jsonString, forKey: .extraPayload)
      }
    }
  }

  // Manual decoding to handle [String: Any]
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    title = try container.decode(String.self, forKey: .title)
    artist = try container.decode(String.self, forKey: .artist)
    album = try container.decode(String.self, forKey: .album)
    duration = try container.decode(Double.self, forKey: .duration)
    url = try container.decode(String.self, forKey: .url)
    artwork = try container.decodeIfPresent(String.self, forKey: .artwork)

    if let jsonString = try? container.decodeIfPresent(String.self, forKey: .extraPayload),
       let jsonData = jsonString.data(using: .utf8) {
      extraPayload = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any]
    } else {
      extraPayload = nil
    }
  }

  // Initializer for code creation
  init(id: String, title: String, artist: String, album: String, duration: Double, url: String, artwork: String?, extraPayload: [String: Any]?) {
    self.id = id
    self.title = title
    self.artist = artist
    self.album = album
    self.duration = duration
    self.url = url
    self.artwork = artwork
    self.extraPayload = extraPayload
  }
}
