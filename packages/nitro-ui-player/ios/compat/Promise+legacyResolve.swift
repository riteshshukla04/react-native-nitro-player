internal import NitroModules

/// Nitro 1.0 renamed `resolve(withResult:)` and `reject(withError:)`; keeps call sites identical to
/// react-native-nitro-player.
extension Promise {
  func resolve(withResult result: T) {
    resolve(result: result)
  }

  func reject(withError error: any Error) {
    reject(error: error)
  }
}
