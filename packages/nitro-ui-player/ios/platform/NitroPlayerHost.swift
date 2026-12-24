//
//  NitroPlayerHost.swift
//  NitroPlayer
//

/// What the shared player code in nitro-player-core needs from NitroUI.
enum NitroPlayerHost {
  /// NitroUI starts JavaScript with its window, so a CarPlay launch without the phone UI cannot start it here.
  static func startJavaScriptIfNeeded() {}
}
