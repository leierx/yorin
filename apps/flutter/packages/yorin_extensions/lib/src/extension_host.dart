/// The extension host as the app sees it: one call taking and answering JSON objects, plus events.
abstract interface class ExtensionHost {
  /// Runs [method] (`repo`, `install`, `installed`, `uninstall`, `sources`, `popular`, `latest`, `search`,
  /// `filters`, `details`, `chapters`, `pages`, `image`, `cover`, `preferences`) with [args].
  ///
  /// Answers the host's answer object, `{'result': ...}` (the result may be any JSON value, a list for `sources`);
  /// an `{'error': {code, message}}` answer throws [ExtensionHostException].
  Future<Map<String, Object?>> call(String method, Map<String, Object?> args);

  /// Install progress and log lines.
  Stream<HostEvent> events();
}

extension ExtensionHostResult on ExtensionHost {
  /// The `result` of [call].
  Future<Object?> result(String method, [Map<String, Object?> args = const {}]) async =>
      (await call(method, args))['result'];
}

/// An `error` answer: its code (`network`, `http`, `unsupported`, `untrusted`, `unknownSource`, …) and message.
class ExtensionHostException implements Exception {
  const ExtensionHostException(this.code, this.message);

  final String code;
  final String message;

  /// True when the host does not run on this platform (the iOS stub, or no plugin at all).
  bool get isUnsupported => code == 'unsupported' || code == 'missingPlugin';

  @override
  String toString() => 'ExtensionHostException($code): $message';
}

/// Something the host reports outside a call: `install` progress (`stage`, `pkgName`) or a `log` line
/// (`level`, `message`).
class HostEvent {
  const HostEvent(this.type, this.data);

  factory HostEvent.fromJson(Map<String, Object?> json) => HostEvent((json['type'] as String?) ?? 'unknown', json);

  final String type;
  final Map<String, Object?> data;

  String? get stage => data['stage'] as String?;
  String? get pkgName => data['pkgName'] as String?;
  String? get message => data['message'] as String?;
}
