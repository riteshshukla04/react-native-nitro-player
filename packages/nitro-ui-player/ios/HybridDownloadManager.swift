//
//  HybridDownloadManager.swift
//  NitroPlayer
//
//  Created by Ritesh Shukla on 2026-01-23..
//

import Foundation
import NitroModules

/// Hybrid implementation of DownloadManagerSpec for iOS
/// Bridges Nitro modules with the native DownloadManagerCore implementation
final class HybridDownloadManager: HybridDownloadManagerSpec {

  // MARK: - Properties

  private let core: DownloadManagerCore

  // MARK: - Initialization

  override init() throws {
    core = DownloadManagerCore.shared
    try super.init()
  }

  // MARK: - Configuration

  func configure(config: DownloadConfig) throws {
    core.configure(config)
  }

  func getConfig() throws -> DownloadConfig {
    return core.getConfig()
  }

  // MARK: - Download Operations

  func downloadTrack(track: TrackItem, playlistId: String?) throws -> any Promise<String> {
    return .async {
      return self.core.downloadTrack(track: track, playlistId: playlistId)
    }
  }

  func downloadPlaylist(playlistId: String, tracks: [TrackItem]) throws -> any Promise<[String]> {
    return .async {
      return self.core.downloadPlaylist(playlistId: playlistId, tracks: tracks)
    }
  }

  // MARK: - Download Control

  func pauseDownload(downloadId: String) throws -> any Promise<Void> {
    return .async {
      self.core.pauseDownload(downloadId: downloadId)
    }
  }

  func resumeDownload(downloadId: String) throws -> any Promise<Void> {
    return .async {
      self.core.resumeDownload(downloadId: downloadId)
    }
  }

  func cancelDownload(downloadId: String) throws -> any Promise<Void> {
    return .async {
      self.core.cancelDownload(downloadId: downloadId)
    }
  }

  func retryDownload(downloadId: String) throws -> any Promise<Void> {
    return .async {
      self.core.retryDownload(downloadId: downloadId)
    }
  }

  func pauseAllDownloads() throws -> any Promise<Void> {
    return .async {
      self.core.pauseAllDownloads()
    }
  }

  func resumeAllDownloads() throws -> any Promise<Void> {
    return .async {
      self.core.resumeAllDownloads()
    }
  }

  func cancelAllDownloads() throws -> any Promise<Void> {
    return .async {
      self.core.cancelAllDownloads()
    }
  }

  // MARK: - Download Status

  func getDownloadTask(downloadId: String) throws -> Variant_NullType_DownloadTask {
    if let task = core.getDownloadTask(downloadId: downloadId) {
      return Variant_NullType_DownloadTask.second(task)
    }
    return Variant_NullType_DownloadTask.first(NullType.null)
  }

  func getActiveDownloads() throws -> [DownloadTask] {
    return core.getActiveDownloads()
  }

  func getQueueStatus() throws -> DownloadQueueStatus {
    return core.getQueueStatus()
  }

  func isDownloading(trackId: String) throws -> Bool {
    return core.isDownloading(trackId: trackId)
  }

  func getDownloadState(trackId: String) throws -> DownloadState {
    return core.getDownloadState(trackId: trackId) ?? .pending
  }

  // MARK: - Downloaded Content Queries

  func isTrackDownloaded(trackId: String) throws -> any Promise<Bool> {
    .async { self.core.isTrackDownloaded(trackId: trackId) }
  }

  func isPlaylistDownloaded(playlistId: String) throws -> any Promise<Bool> {
    .async { self.core.isPlaylistDownloaded(playlistId: playlistId) }
  }

  func isPlaylistPartiallyDownloaded(playlistId: String) throws -> any Promise<Bool> {
    .async { self.core.isPlaylistPartiallyDownloaded(playlistId: playlistId) }
  }

  func getDownloadedTrack(trackId: String) throws -> any Promise<Variant_NullType_DownloadedTrack> {
    .async {
      if let track = self.core.getDownloadedTrack(trackId: trackId) {
        return Variant_NullType_DownloadedTrack.second(track)
      }
      return Variant_NullType_DownloadedTrack.first(NullType.null)
    }
  }

  func getAllDownloadedTracks() throws -> any Promise<[DownloadedTrack]> {
    .async { self.core.getAllDownloadedTracks() }
  }

  func getDownloadedPlaylist(playlistId: String) throws -> any Promise<Variant_NullType_DownloadedPlaylist> {
    .async {
      if let playlist = self.core.getDownloadedPlaylist(playlistId: playlistId) {
        return Variant_NullType_DownloadedPlaylist.second(playlist)
      }
      return Variant_NullType_DownloadedPlaylist.first(NullType.null)
    }
  }

  func getAllDownloadedPlaylists() throws -> any Promise<[DownloadedPlaylist]> {
    .async { self.core.getAllDownloadedPlaylists() }
  }

  func getLocalPath(trackId: String) throws -> any Promise<Variant_NullType_String> {
    .async {
      if let path = self.core.getLocalPath(trackId: trackId) {
        return Variant_NullType_String.second(path)
      }
      return Variant_NullType_String.first(NullType.null)
    }
  }

  // MARK: - Deletion

  func deleteDownloadedTrack(trackId: String) throws -> any Promise<Void> {
    return .async {
      self.core.deleteDownloadedTrack(trackId: trackId)
    }
  }

  func deleteDownloadedPlaylist(playlistId: String) throws -> any Promise<Void> {
    return .async {
      self.core.deleteDownloadedPlaylist(playlistId: playlistId)
    }
  }

  func deleteAllDownloads() throws -> any Promise<Void> {
    return .async {
      self.core.deleteAllDownloads()
    }
  }

  // MARK: - Storage Management

  func getStorageInfo() throws -> any Promise<DownloadStorageInfo> {
    return .async {
      return self.core.getStorageInfo()
    }
  }

  func syncDownloads() throws -> any Promise<Double> {
    .async { Double(self.core.syncDownloads()) }
  }

  // MARK: - Playback Source Preference

  func setPlaybackSourcePreference(preference: PlaybackSource) throws {
    core.setPlaybackSourcePreference(preference)
  }

  func getPlaybackSourcePreference() throws -> PlaybackSource {
    return core.getPlaybackSourcePreference()
  }

  func getEffectiveUrl(track: TrackItem) throws -> any Promise<String> {
    .async { self.core.getEffectiveUrl(track: track) }
  }

  // MARK: - Event Callbacks

  private var progressCallbackIds: [UUID] = []
  private var stateChangeCallbackIds: [UUID] = []
  private var completeCallbackIds: [UUID] = []

  func onDownloadProgress(callback jsCallback: any Callback<(DownloadProgress), Void>) throws {
    let callback: (DownloadProgress) -> Void = { jsCallback($0) }
    NitroPlayerLogger.log("HybridDownloadManager", "onDownloadProgress callback registered")
    progressCallbackIds.append(core.addProgressCallback(callback))
  }

  func onDownloadStateChange(
    callback jsCallback: any Callback<(String, String, DownloadState, DownloadError?), Void>) throws {
    let callback: (String, String, DownloadState, DownloadError?) -> Void = { jsCallback($0, $1, $2, $3) }
    NitroPlayerLogger.log("HybridDownloadManager", "onDownloadStateChange callback registered")
    stateChangeCallbackIds.append(core.addStateChangeCallback(callback))
  }

  func onDownloadComplete(callback jsCallback: any Callback<(DownloadedTrack), Void>) throws {
    let callback: (DownloadedTrack) -> Void = { jsCallback($0) }
    NitroPlayerLogger.log("HybridDownloadManager", "onDownloadComplete callback registered")
    completeCallbackIds.append(core.addCompleteCallback(callback))
  }

  deinit {
    progressCallbackIds.forEach { core.removeProgressCallback(id: $0) }
    stateChangeCallbackIds.forEach { core.removeStateChangeCallback(id: $0) }
    completeCallbackIds.forEach { core.removeCompleteCallback(id: $0) }
  }
}
