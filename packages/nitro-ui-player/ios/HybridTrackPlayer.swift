//
//  HybridTrackPlayer.swift
//  NitroPlayer
//
//  Created by Ritesh Shukla on 10/12/25.
//

import Foundation
import NitroModules

/// Hybrid implementation of TrackPlayerSpec for iOS
/// Bridges Nitro modules with the native TrackPlayerCore implementation
final class HybridTrackPlayer: HybridTrackPlayerSpec {
  // MARK: - Properties

  private let core: TrackPlayerCore

  /// Stable listener IDs for cleanup on deinit
  private var listenerIds: [(String, Int64)] = []

  // MARK: - Initialization

  override init() throws {
    core = TrackPlayerCore.shared
    try super.init()
  }

  // MARK: - Ordered dispatch
  //
  // `.async` starts an unordered Task, so the hop onto the player queue used
  // to happen at an arbitrary later point: two calls made in order from JS could
  // reach the player in reverse order (play-then-pause landing as pause-then-play).
  // `.parallel(core.playerQueue)` enqueues synchronously — on the JS thread, at call
  // time — so the serial queue's FIFO order equals the JS call order.


  // MARK: - Playback Control (async Promise<Void>)

  func play() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.playOnQueue() }
  }

  func pause() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.pauseOnQueue() }
  }

  func seek(position: Double) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.seekOnQueue(position: position) }
  }

  func skipToNext() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.skipToNextOnQueue() }
  }

  func skipToPrevious() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.skipToPreviousOnQueue() }
  }

  func playSong(songId: String, fromPlaylist: String?) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.playSongInternal(songId: songId, fromPlaylist: fromPlaylist) }
  }

  func skipToIndex(index: Double) throws -> any Promise<Bool> {
    .parallel(core.playerQueue) { self.core.skipToIndexOnQueue(index: Int(index)) }
  }

  // MARK: - Repeat / Volume / Config

  func setRepeatMode(mode: RepeatMode) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.setRepeatModeOnQueue(mode: mode) }
  }

  func getRepeatMode() throws -> RepeatMode {
    core.getRepeatMode()
  }

  func setVolume(volume: Double) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.setVolumeOnQueue(volume: volume) }
  }

  func configure(config: PlayerConfig) throws -> any Promise<Void> {
    .parallel(core.playerQueue) {
      // Checked first: a bad button config rejects before anything else is applied
      let notificationButtons = try config.notificationButtons.map { try IOSButtonConfig($0.ios) }
      self.core.configureOnQueue(
        androidAutoEnabled: config.androidAutoEnabled,
        carPlayEnabled: config.carPlayEnabled,
        showInNotification: config.showInNotification,
        lookaheadCount: config.lookaheadCount.map { Int($0) },
        remoteSkipForwardInterval: config.remoteSkipForwardInterval,
        remoteSkipBackwardInterval: config.remoteSkipBackwardInterval,
        preferRemoteSkipIntervals: config.preferRemoteSkipIntervals,
        notificationButtons: notificationButtons
      )
    }
  }

  // MARK: - Notification buttons

  func setNotificationButtonState(state: NotificationButtonState) throws {
    // Through the player queue, so it lands after any configure() called before it
    core.playerQueue.async { [core] in
      DispatchQueue.main.async {
        core.mediaSessionManager?.setNotificationButtonState(
          buttonId: state.buttonId, trackIds: state.trackIds, isActive: state.isActive)
      }
    }
  }

  func onNotificationButtonPress(
    callback jsCallback: any Callback<(String, TrackItem, NotificationButtonEvent), Void>) throws {
    let callback: (String, TrackItem, NotificationButtonEvent) -> Void = { jsCallback($0, $1, $2) }
    let id = core.addOnNotificationButtonPressListener(callback)
    listenerIds.append(("onNotificationButtonPress", id))
  }

  // MARK: - Queue / State reads

  func getActualQueue() throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.getActualQueueInternal() }
  }

  func getState() throws -> any Promise<PlayerState> {
    .parallel(core.playerQueue) { self.core.getStateInternal() }
  }

  func getCurrentTrackIndex() throws -> any Promise<Double> {
    .parallel(core.playerQueue) { Double(self.core.currentTrackIndex) }
  }

  // MARK: - URL updates / lazy loading

  func updateTracks(tracks: [TrackItem]) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.updateTracksInternal(tracks: tracks) }
  }

  func getTracksById(trackIds: [String]) throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.getPlaylistManager().getTracksById(trackIds: trackIds) }
  }

  func getTracksNeedingUrls() throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.getTracksNeedingUrlsInternal() }
  }

  func getNextTracks(count: Double) throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.getNextTracksInternal(count: Int(count)) }
  }

  // MARK: - Playback speed
  func setPlaybackSpeed(speed: Double) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { try self.core.setPlaybackSpeedOnQueue(speed) }
  }

  func getPlaybackSpeed() throws -> any Promise<Double> {
    .parallel(core.playerQueue) { self.core.currentPlaybackSpeed }
  }

  // MARK: - Temporary queue v2

  func addToUpNext(trackId: String) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { try self.core.addToUpNextOnQueue(trackId: trackId) }
  }

  func playNext(trackId: String) throws -> any Promise<Void> {
    .parallel(core.playerQueue) { try self.core.playNextOnQueue(trackId: trackId) }
  }

  func removeFromPlayNext(trackId: String) throws -> any Promise<Bool> {
    .parallel(core.playerQueue) { self.core.removeFromPlayNextOnQueue(trackId: trackId) }
  }

  func removeFromUpNext(trackId: String) throws -> any Promise<Bool> {
    .parallel(core.playerQueue) { self.core.removeFromUpNextOnQueue(trackId: trackId) }
  }

  func clearPlayNext() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.clearPlayNextOnQueue() }
  }

  func clearUpNext() throws -> any Promise<Void> {
    .parallel(core.playerQueue) { self.core.clearUpNextOnQueue() }
  }

  func reorderTemporaryTrack(trackId: String, newIndex: Double) throws -> any Promise<Bool> {
    .parallel(core.playerQueue) { self.core.reorderTemporaryTrackOnQueue(trackId: trackId, newIndex: Int(newIndex)) }
  }

  func getPlayNextQueue() throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.playNextStack }
  }

  func getUpNextQueue() throws -> any Promise<[TrackItem]> {
    .parallel(core.playerQueue) { self.core.upNextQueue }
  }

  // MARK: - Android Auto (iOS no-op)

  func onAndroidAutoConnectionChange(callback jsCallback: any Callback<(Bool), Void>) throws {
    let callback: (Bool) -> Void = { jsCallback($0) }
    // No-op on iOS
  }

  func appStartedWithNotification(callback jsCallback: any Callback<(TrackItem), Void>) throws {
    let callback: (TrackItem) -> Void = { jsCallback($0) }
    // No-op on iOS — Now Playing controls never launch the app
  }

  func isAndroidAutoConnected() throws -> Bool { false }

  // MARK: - Event listeners (v2 — store IDs for cleanup)

  func onChangeTrack(callback jsCallback: any Callback<(TrackItem, Reason?), Void>) throws {
    let callback: (TrackItem, Reason?) -> Void = { jsCallback($0, $1) }
    let id = core.addOnChangeTrackListener(callback)
    listenerIds.append(("onChangeTrack", id))
  }

  func onPlaybackStateChange(callback jsCallback: any Callback<(TrackPlayerState, Reason?), Void>) throws {
    let callback: (TrackPlayerState, Reason?) -> Void = { jsCallback($0, $1) }
    let id = core.addOnPlaybackStateChangeListener(callback)
    listenerIds.append(("onPlaybackStateChange", id))
  }

  func onSeek(callback jsCallback: any Callback<(Double, Double), Void>) throws {
    let callback: (Double, Double) -> Void = { jsCallback($0, $1) }
    let id = core.addOnSeekListener(callback)
    listenerIds.append(("onSeek", id))
  }

  func onPlaybackProgressChange(callback jsCallback: any Callback<(Double, Double, Bool?), Void>) throws {
    let callback: (Double, Double, Bool?) -> Void = { jsCallback($0, $1, $2) }
    let id = core.addOnProgressListener(callback)
    listenerIds.append(("onPlaybackProgressChange", id))
  }

  func onTracksNeedUpdate(callback jsCallback: any Callback<([TrackItem], Double), Void>) throws {
    let callback: ([TrackItem], Double) -> Void = { jsCallback($0, $1) }
    let id = core.addOnTracksNeedUpdateListener { tracks, lookahead in
      callback(tracks, Double(lookahead))
    }
    listenerIds.append(("onTracksNeedUpdate", id))
  }

  func onTimedMetadata(callback jsCallback: any Callback<(TimedMetadata), Void>) throws {
    let callback: (TimedMetadata) -> Void = { jsCallback($0) }
    let id = core.addOnTimedMetadataListener(callback)
    listenerIds.append(("onTimedMetadata", id))
  }

  func onTemporaryQueueChange(callback jsCallback: any Callback<([TrackItem], [TrackItem]), Void>) throws {
    let callback: ([TrackItem], [TrackItem]) -> Void = { jsCallback($0, $1) }
    let id = core.addOnTemporaryQueueChangeListener(callback)
    listenerIds.append(("onTemporaryQueueChange", id))
  }

  // MARK: - Cleanup

  deinit {
    for (type, id) in listenerIds {
      switch type {
      case "onChangeTrack":           _ = core.removeOnChangeTrackListener(id: id)
      case "onPlaybackStateChange":   _ = core.removeOnPlaybackStateChangeListener(id: id)
      case "onSeek":                  _ = core.removeOnSeekListener(id: id)
      case "onPlaybackProgressChange":_ = core.removeOnProgressListener(id: id)
      case "onTracksNeedUpdate":      _ = core.removeOnTracksNeedUpdateListener(id: id)
      case "onTemporaryQueueChange":  _ = core.removeOnTemporaryQueueChangeListener(id: id)
      case "onTimedMetadata":         _ = core.removeOnTimedMetadataListener(id: id)
      case "onNotificationButtonPress": _ = core.removeOnNotificationButtonPressListener(id: id)
      default: break
      }
    }
  }
}
