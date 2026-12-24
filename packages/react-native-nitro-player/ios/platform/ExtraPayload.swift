//
//  ExtraPayload.swift
//  NitroPlayer
//

import NitroModules

/// The native type of `TrackItem.extraPayload`, which nitro-player-core saves and restores.
/// Nitro 0.35 generates it as `AnyMap`; `AnyMap+JSON.swift` provides `fromJSON(_:)`.
typealias ExtraPayload = AnyMap
