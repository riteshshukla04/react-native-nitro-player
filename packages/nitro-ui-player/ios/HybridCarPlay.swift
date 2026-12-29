//
//  HybridCarPlay.swift
//  NitroPlayer
//

import Foundation
import NitroModules

final class HybridCarPlay: HybridCarPlaySpec {
  private let manager = CarPlayManager.shared
  private var connectionListenerIds: [Int64] = []

  func setRoot(rootJson: String) throws {
    try manager.setRoot(json: rootJson)
  }

  func pushTemplate(templateJson: String) throws {
    try manager.push(json: templateJson)
  }

  func popTemplate() throws {
    manager.pop()
  }

  func popToRoot() throws {
    manager.popToRoot()
  }

  func showNowPlaying() throws {
    manager.showNowPlaying()
  }

  func updateTemplate(templateJson: String) throws {
    try manager.update(json: templateJson)
  }

  func reload(templateId: String?) throws {
    manager.reload(templateId: templateId)
  }

  func isConnected() throws -> Bool {
    manager.isConnected
  }

  func onConnectionChange(callback jsCallback: any Callback<(Bool), Void>) throws {
    let callback: (Bool) -> Void = { jsCallback($0) }
    connectionListenerIds.append(manager.addConnectionListener(callback))
  }

  func onSelect(callback jsCallback: any Callback<(String, String), Void>) throws {
    let callback: (String, String) -> Void = { jsCallback($0, $1) }
    manager.setSelectHandler(callback)
  }

  func onLoadTemplate(callback jsCallback: any Callback<(String, String), Void>) throws {
    let callback: (String, String) -> Void = { jsCallback($0, $1) }
    manager.setLoadHandler(callback)
  }

  func resolveTemplate(requestId: String, templateJson: String) throws {
    manager.resolveTemplate(requestId: requestId, json: templateJson)
  }

  func onAlbumArtistPress(callback jsCallback: any Callback<(TrackItem), Void>) throws {
    let callback: (TrackItem) -> Void = { jsCallback($0) }
    manager.setAlbumArtistHandler(callback)
  }

  deinit {
    connectionListenerIds.forEach { manager.removeConnectionListener(id: $0) }
  }
}
