//
//  ExtraPayload.swift
//  NitroPlayer
//

import Foundation
internal import NitroModules

/// The native type of `TrackItem.extraPayload`, which nitro-player-core saves and restores.
/// Nitro 1.0 generates `Record<string, AnyJSON>` as a dictionary of encoded JSON values.
typealias ExtraPayload = [String: AnyJSON]

extension Dictionary where Key == String, Value == AnyJSON {
  /// Restores a saved `extraPayload` from Foundation JSON objects, nested objects and arrays included.
  /// Values Foundation cannot encode as JSON are dropped.
  static func fromJSON(_ dictionary: [String: Any?]) -> [String: AnyJSON] {
    var result: [String: AnyJSON] = [:]
    for (key, value) in dictionary {
      let object = value ?? NSNull()
      // data(withJSONObject:) raises an Objective-C exception for invalid input, so check first.
      guard JSONSerialization.isValidJSONObject([object]),
        let data = try? JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
      else { continue }
      result[key] = AnyJSON(data: data)
    }
    return result
  }

  /// Each value decoded to a Foundation JSON object: String, NSNumber, NSNull, arrays and dictionaries.
  func toDictionary() -> [String: Any] {
    var result: [String: Any] = [:]
    for (key, json) in self {
      if let value = try? JSONSerialization.jsonObject(with: json.data, options: [.fragmentsAllowed]) {
        result[key] = value
      }
    }
    return result
  }
}
