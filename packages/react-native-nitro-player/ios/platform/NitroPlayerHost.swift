//
//  NitroPlayerHost.swift
//  NitroPlayer
//

/// What the shared player code in nitro-player-core needs from React Native.
enum NitroPlayerHost {
  /// CarPlay can launch the app without its phone UI; JS must run for templates and lazy URLs.
  static func startJavaScriptIfNeeded() {
    ReactNativeStarter.startIfNeeded()
  }
}
