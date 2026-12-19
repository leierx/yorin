import 'dart:async';
import 'dart:convert';

import '../js/js_engine.dart';
import '../runtime/js_sandbox.dart';
import 'media_aes.dart';
import 'media_errors.dart';
import 'media_models.dart';
import 'media_prelude.dart';
import 'media_transport.dart';

/// One media source's script scope: the `__mediaHost` bridge, the prelude, the script (MangaKit `MediaJSContext`).
///
/// The scope is a [JsSandbox], so sources never share globals with each other or with manga extensions
/// (docs/MEDIA-HOST.md "Load sequence"). HTTP runs in Dart and calls the script's callback when it ends; timers are
/// Dart [Timer]s that fire the script's callback. Everything happens on the Dart isolate, so no locking.
class MediaJsContext {
  MediaJsContext._(this.sourceId, this._transport, this._log);

  final String sourceId;
  final MediaHttpTransport _transport;
  final void Function(String level, String message) _log;
  late final JsSandbox _sandbox;
  late final MediaSourceDescription description;
  final _timers = <int, Timer>{};
  final _calls = <int, Completer<String>>{};
  var _nextCall = 1;
  var _disposed = false;

  /// The methods the prelude knows; a Zangetsu script defines them as plain global functions.
  static const methods = [
    'getInfo', 'getHome', 'getHomePage', 'popular', 'latest', 'search', 'getDetail', 'getEpisodes',
    'getVideoSources', 'getSettings',
  ];

  /// Creates the scope and runs the load sequence: bridge and globals, prelude, script, `describe()`. Throws
  /// [MediaRuntimeException] (`load` or `unsupportedApi`).
  static MediaJsContext load({
    required JsEngines engines,
    required String prelude,
    required String script,
    required String name,
    required String sourceId,
    Map<String, Object?> settings = const {},
    required MediaHttpTransport transport,
    void Function(String level, String message)? log,
  }) {
    final context = MediaJsContext._(sourceId, transport, log ?? (_, _) {});
    context._sandbox = JsSandbox.open(engines, 'media.$name', native: context._native);
    try {
      context._run(_bridge, 'media-host.js');
      context._sandbox.execute('globalThis.__SOURCE_ID = ${jsonEncode(sourceId)};');
      context._applySettings(settings);
      context._run(prelude, 'media-prelude.js');
      context._run(script, '$name.js', exports: [...methods, '__mediaExtension']);
      context.description = context._describe();
    } catch (_) {
      context.dispose();
      rethrow;
    }
    if (context.description.mediaApi > MediaPrelude.mediaApi) {
      context.dispose();
      throw MediaRuntimeException.unsupportedApi(context.description.mediaApi, MediaPrelude.mediaApi);
    }
    return context;
  }

  void _run(String script, String file, {List<String> exports = const []}) {
    try {
      _sandbox.run(script, file: file, exports: exports);
    } on JsEngineException catch (e) {
      throw MediaRuntimeException.load('$file: ${e.message}');
    }
  }

  MediaSourceDescription _describe() {
    final String? json;
    try {
      json = _sandbox.evaluate('__mediaRuntime.describe()');
    } on JsEngineException catch (e) {
      final required = RegExp(r'needs mediaApi (\d+)').firstMatch(e.message)?.group(1);
      if (required != null) throw MediaRuntimeException.unsupportedApi(int.parse(required), MediaPrelude.mediaApi);
      throw MediaRuntimeException.load(e.message);
    }
    Object? decoded;
    try {
      decoded = json == null ? null : jsonDecode(json);
    } on FormatException {
      decoded = null;
    }
    if (decoded is! Map) throw MediaRuntimeException.load('describe() returned unexpected data');
    return MediaSourceDescription.fromJson(decoded);
  }

  /// `__mediaRuntime.invoke(method, argumentsJSON, callback)`: the result JSON. Throws the mapped error
  /// ([ChallengeRequired], [MediaSourceException]); [MediaCallCancelled] when [cancel] completes first (the script's
  /// late answer is then dropped).
  Future<String> invoke(String method, String argumentsJson, {Future<void>? cancel}) {
    if (_disposed) return Future.error(MediaRuntimeException.load('the source was unloaded'));
    final id = _nextCall++;
    final completer = _calls[id] = Completer<String>();
    cancel?.then((_) {
      if (_calls.remove(id) case final waiting? when !waiting.isCompleted) {
        waiting.completeError(const MediaCallCancelled());
      }
    });
    try {
      _sandbox.execute('__yorinMedia.invoke($id, ${jsonEncode(method)}, ${jsonEncode(argumentsJson)});');
    } on JsEngineException catch (e) {
      _calls.remove(id);
      if (!completer.isCompleted) completer.completeError(MediaSourceException(method: method, message: e.message));
    }
    return completer.future.then((value) => value, onError: (Object error) {
      if (error is _ScriptFailure) throw mediaErrorFromMessage(error.message, method);
      throw error;
    });
  }

  /// Replaces `__settings` (the whole object, as the host contract asks).
  void setSettings(Map<String, Object?> values) {
    if (!_disposed) _applySettings(values);
  }

  void _applySettings(Map<String, Object?> values) =>
      _sandbox.execute('globalThis.__settings = ${jsonEncode({sourceId: values})};');

  /// Stops timers and in-flight calls; later callbacks are dropped.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    for (final call in _calls.values) {
      if (!call.isCompleted) call.completeError(MediaRuntimeException.load('the source was unloaded'));
    }
    _calls.clear();
    _sandbox.close();
  }

  // The bridge: what `__native(op, ...)` reaches.

  Object? _native(String op, List<Object?> args) {
    int i(int index) => (args[index]! as num).toInt();
    switch (op) {
      case 'http':
        _startHttp(i(0), '${args[1]}');
      case 'setTimer':
        _addTimer(i(0), (args[1] as num?)?.toDouble() ?? 0);
      case 'clearTimer':
        _timers.remove(i(0))?.cancel();
      case 'aes':
        return MediaAes.handle('${args[0]}');
      case 'log':
        _log('${args[0]}', '[media.$sourceId] ${args[1]}');
      case 'complete':
        _complete(i(0), args[1] as String?, args[2] as String?);
      default:
        throw ArgumentError('Unknown host function $op');
    }
    return null;
  }

  void _complete(int id, String? error, String? result) {
    final completer = _calls.remove(id);
    if (completer == null || completer.isCompleted) return;
    if (error != null) {
      completer.completeError(_ScriptFailure(error));
    } else {
      completer.complete(result ?? 'null');
    }
  }

  void _addTimer(int id, double ms) {
    final delay = ms.isFinite && ms > 0 ? ms : 0;
    _timers.remove(id)?.cancel();
    _timers[id] = Timer(Duration(microseconds: (delay * 1000).round()), () {
      if (_disposed || _timers.remove(id) == null) return;
      _deliver('__yorinMedia.fire($id);');
    });
  }

  void _startHttp(int id, String json) {
    MediaHttpRequest request;
    try {
      request = MediaHttpRequest.fromJson(jsonDecode(json) as Map<String, Object?>);
    } catch (e) {
      scheduleMicrotask(() => _deliver('__yorinMedia.deliver($id, ${jsonEncode('Invalid HTTP request: $e')}, null);'));
      return;
    }
    () async {
      String? error;
      String? reply;
      try {
        final exchange = await _transport.send(request).timeout(Duration(milliseconds: request.timeoutMs));
        reply = exchange.toBridgeJson(request.responseType);
      } on TimeoutException {
        error = 'timeout after ${request.timeoutMs} ms';
      } catch (e) {
        error = mediaBridgeMessage(e);
      }
      _deliver('__yorinMedia.deliver($id, ${jsonEncode(error)}, ${jsonEncode(reply)});');
    }();
  }

  void _deliver(String statement) {
    if (_disposed) return;
    try {
      _sandbox.execute(statement);
    } on JsEngineException catch (e) {
      _log('error', '[media.$sourceId] ${e.message}');
    }
  }

  /// `__mediaHost` (docs/MEDIA-HOST.md) on the sandbox's `__native`, and the hooks Dart calls back through.
  static const _bridge = '''
(function () {
  var callbacks = {};
  var nextRequest = 1;
  var timers = {};
  var nextTimer = 1;
  globalThis.__mediaHost = {
    apiLevel: ${MediaPrelude.mediaApi},
    http: function (json, callback) {
      var id = nextRequest++;
      callbacks[id] = callback;
      try {
        __native("http", id, String(json));
      } catch (e) {
        delete callbacks[id];
        callback(String(e && e.message ? e.message : e), null);
      }
    },
    setTimer: function (ms, callback) {
      var id = nextTimer++;
      timers[id] = callback;
      __native("setTimer", id, Number(ms) || 0);
      return id;
    },
    clearTimer: function (id) {
      if (Object.prototype.hasOwnProperty.call(timers, id)) {
        delete timers[id];
        __native("clearTimer", id);
      }
    },
    aes: function (json) { return __native("aes", String(json)); },
    log: function (level, message) { __native("log", String(level), String(message)); }
  };
  globalThis.__yorinMedia = {
    deliver: function (id, error, result) {
      var callback = callbacks[id];
      delete callbacks[id];
      if (callback) callback(error, result);
    },
    fire: function (id) {
      var callback = timers[id];
      delete timers[id];
      if (callback) callback();
    },
    invoke: function (call, method, argsJSON) {
      __mediaRuntime.invoke(method, argsJSON, function (error, result) {
        __native("complete", call, error === null || error === undefined ? null : String(error),
          result === null || result === undefined ? null : String(result));
      });
    }
  };
})();
''';
}

class _ScriptFailure implements Exception {
  const _ScriptFailure(this.message);
  final String message;
}
