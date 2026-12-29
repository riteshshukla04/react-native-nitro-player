//
//  HybridCast.swift
//  NitroPlayer
//
//  Nitro module exposing the Google Cast control surface to JS. Actual playback
//  routing to/from the Cast device lives in TrackPlayerCore (see TrackPlayerCast).
//

import Foundation
import NitroModules

final class HybridCast: HybridCastSpec {
  private let core: TrackPlayerCore
  private var listenerIds: [Int64] = []
  private var castUrlListenerIds: [Int64] = []

  override init() throws {
    core = TrackPlayerCore.shared
    try super.init()
  }

  func configure(receiverApplicationId: String?) throws -> any Promise<Void> {
    .async { self.core.castConfigure(receiverApplicationId: receiverApplicationId) }
  }

  func isCasting() throws -> Bool {
    core.isCasting
  }

  func getCastState() throws -> CastState {
    core.castGetState()
  }

  func getCastDeviceName() throws -> Variant_NullType_String {
    if let name = core.castGetDeviceName() {
      return .second(name)
    }
    return .first(NullType.null)
  }

  func showCastPicker() throws {
    core.castShowPicker()
  }

  func endCastSession() throws -> any Promise<Void> {
    .async { self.core.castEndSession() }
  }

  func onCastStateChange(callback jsCallback: any Callback<(CastState, Variant_NullType_String), Void>) throws {
    let callback: (CastState, Variant_NullType_String?) -> Void = { jsCallback($0, $1 ?? .first(NullType.null)) }
    // Additive like the other callbacks: replacing would drop the hooks' shared listener.
    let id = core.addOnCastStateChangeListener { state, deviceName in
      callback(state, deviceName.map { .second($0) })
    }
    listenerIds.append(id)
  }

  func onTracksNeedCastUrls(callback jsCallback: any Callback<([TrackItem]), Void>) throws {
    let callback: ([TrackItem]) -> Void = { jsCallback($0) }
    // Replaces any earlier callback; add the new one first so the app never looks unregistered in between.
    let previous = castUrlListenerIds
    castUrlListenerIds = [core.addOnTracksNeedCastUrlsListener(callback)]
    for id in previous { core.removeOnTracksNeedCastUrlsListener(id: id) }
  }

  func setCastUrls(urls: [String: String]) throws -> any Promise<Void> {
    // Runs on the player queue, where the cast queue is built.
    let promise: any Promise<Void> = .pending()
    core.playerQueue.async {
      self.core.setCastUrlsInternal(urls)
      promise.resolve(withResult: ())
    }
    return promise
  }

  deinit {
    for id in listenerIds { core.removeOnCastStateChangeListener(id: id) }
    listenerIds.removeAll()
    for id in castUrlListenerIds { core.removeOnTracksNeedCastUrlsListener(id: id) }
    castUrlListenerIds.removeAll()
  }
}
