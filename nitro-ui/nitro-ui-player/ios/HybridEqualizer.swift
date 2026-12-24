//
//  HybridEqualizer.swift
//  NitroPlayer
//
//  Created by Ritesh Shukla on 04/02/26.
//

import Foundation
import NitroModules

final class HybridEqualizer: HybridEqualizerSpec {
  // MARK: - Properties

  private let core: EqualizerCore
  private var listenerIds: [(String, Int64)] = []

  // MARK: - Initialization

  override init() throws {
    core = EqualizerCore.shared
    try super.init()
  }

  // MARK: - Enable/Disable

  func setEnabled(enabled: Bool) throws -> any Promise<Void> {
    .async { _ = self.core.setEnabled(enabled) }
  }

  func isEnabled() throws -> Bool {
    core.isEnabled()
  }

  // MARK: - Band Control

  func getBands() throws -> any Promise<[EqualizerBand]> {
    .async { self.core.getBands() }
  }

  func setBandGain(bandIndex: Double, gainDb: Double) throws -> any Promise<Void> {
    .async { _ = self.core.setBandGain(bandIndex: Int(bandIndex), gainDb: gainDb) }
  }

  func setAllBandGains(gains: [Double]) throws -> any Promise<Void> {
    .async { _ = self.core.setAllBandGains(gains) }
  }

  func getBandRange() throws -> GainRange {
    core.getBandRange()
  }

  // MARK: - Presets

  func getPresets() throws -> [EqualizerPreset] {
    core.getPresets()
  }

  func getBuiltInPresets() throws -> [EqualizerPreset] {
    core.getBuiltInPresets()
  }

  func getCustomPresets() throws -> [EqualizerPreset] {
    core.getCustomPresets()
  }

  func applyPreset(presetName: String) throws -> any Promise<Void> {
    .async { _ = self.core.applyPreset(presetName) }
  }

  func getCurrentPresetName() throws -> Variant_NullType_String {
    if let name = core.getCurrentPresetName() {
      return .second(name)
    }
    return .first(NullType.null)
  }

  func saveCustomPreset(name: String) throws -> any Promise<Void> {
    .async { _ = self.core.saveCustomPreset(name) }
  }

  func deleteCustomPreset(name: String) throws -> any Promise<Void> {
    .async { _ = self.core.deleteCustomPreset(name) }
  }

  // MARK: - State

  func getState() throws -> any Promise<EqualizerState> {
    .async { self.core.getState() }
  }

  func reset() throws -> any Promise<Void> {
    .async { self.core.reset() }
  }

  // MARK: - Event listeners (v2 — store IDs for cleanup)

  func onEnabledChange(callback jsCallback: any Callback<(Bool), Void>) throws {
    let callback: (Bool) -> Void = { jsCallback($0) }
    let id = core.addOnEnabledChangeListener(callback)
    listenerIds.append(("onEnabledChange", id))
  }

  func onBandChange(callback jsCallback: any Callback<([EqualizerBand]), Void>) throws {
    let callback: ([EqualizerBand]) -> Void = { jsCallback($0) }
    let id = core.addOnBandChangeListener(callback)
    listenerIds.append(("onBandChange", id))
  }

  func onPresetChange(callback jsCallback: any Callback<(Variant_NullType_String), Void>) throws {
    let callback: (Variant_NullType_String?) -> Void = { jsCallback($0 ?? .first(NullType.null)) }
    let id = core.addOnPresetChangeListener(callback)
    listenerIds.append(("onPresetChange", id))
  }

  // MARK: - Cleanup

  deinit {
    for (type, id) in listenerIds {
      switch type {
      case "onEnabledChange": _ = core.removeOnEnabledChangeListener(id: id)
      case "onBandChange":    _ = core.removeOnBandChangeListener(id: id)
      case "onPresetChange":  _ = core.removeOnPresetChangeListener(id: id)
      default: break
      }
    }
  }
}
