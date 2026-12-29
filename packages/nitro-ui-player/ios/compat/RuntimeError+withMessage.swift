internal import NitroModules

/// Nitro 1.0 dropped `RuntimeError.error(withMessage:)`; keeps call sites identical to react-native-nitro-player.
extension RuntimeError {
  static func error(withMessage message: String) -> RuntimeError {
    RuntimeError(message)
  }
}
