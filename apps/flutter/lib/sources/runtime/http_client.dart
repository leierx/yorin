import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../js/js_http.dart';
import '../js/network_guard.dart';
import 'browser_state.dart';
import 'challenge.dart';
import 'cloudflare.dart';
import 'cookie_store.dart';
import 'http_models.dart';
import 'rate_limit.dart';
import '../../l10n/l10n.dart';

export 'http_models.dart';

/// HTTP for sources: the Dart port of MangaKit's `HTTPClient` (which replaces OkHttp plus keiyoushi's `get`/`post`,
/// `rateLimit` and `addCookie` helpers), on dio.
///
/// - **Cookies** live in one [CookieStore], shared with the challenge WebView, so clearance cookies it copies in are
///   sent. The client attaches and stores cookies itself, `Set-Cookie` on redirects included.
/// - **Redirects** are followed here, one hop at a time, so the [NetworkGuard] (when set) checks every hop.
/// - **Rate limits** are per client, like upstream's per-source `OkHttpClient`.
/// - **Headers**: [defaultHeaders] (with the User-Agent) apply to every request; headers on a request win. After the
///   user opened a site in the WebView, its User-Agent replaces the default one there.
/// - **Cloudflare**: a challenged answer goes to the [ChallengeSolver] (the WebView hand-off) once, then is retried;
///   without a solver it throws [HttpChallengeException]. Hosts whose clearance only works inside the browser are sent
///   through the [BrowserTransport].
class SourceHttpClient {
  SourceHttpClient({
    Dio? dio,
    CookieStore? cookies,
    String userAgent = defaultUserAgent,
    Map<String, String> headers = const {},
    List<RateLimitRule> rateLimits = const [],
    this.cookieRules = const [],
    this.site,
    this.acceptLanguage = 'en-US,en;q=0.9',
    this.challengeSolver,
    this.browserUserAgents,
    this.browserTransport,
    BrowserRouting? browserRouting,
    this.networkGuard,
    ChallengeNotes? notes,
    this.timeout = const Duration(seconds: 30),
    this.maxRedirects = 10,
    this.maxBytes,
  })  : _dio = dio ?? sharedDio,
        cookies = cookies ?? CookieStore.memory(),
        browserRouting = browserTransport == null ? browserRouting : browserRouting ?? BrowserRouting.memory(),
        notes = notes ?? ChallengeNotes.shared,
        defaultHeaders = {'User-Agent': userAgent, ...headers},
        _rateLimiter = RateLimiter(rateLimits) {
    for (final rule in cookieRules) {
      this.cookies.setAll(rule.cookies().entries.map((e) => (e.key, e.value)), domain: rule.domain);
    }
  }

  /// Safari on iPhone, as the iOS app sends. The WebView must send the same string, because clearance cookies are
  /// tied to the User-Agent.
  static const defaultUserAgent = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1';

  /// One connection pool for every source.
  static final sharedDio = Dio();

  final Dio _dio;
  final CookieStore cookies;
  final Map<String, String> defaultHeaders;
  final List<CookieRule> cookieRules;

  /// The source's base URL: the page browser-style requests come from, unless they say otherwise.
  final Uri? site;
  final String acceptLanguage;
  final ChallengeSolver? challengeSolver;
  final WebViewUserAgents? browserUserAgents;
  final BrowserTransport? browserTransport;
  final BrowserRouting? browserRouting;

  /// Set for clients that fetch addresses a third party chose (novel plugins, media scripts): refused on the URL and
  /// every redirect hop. Manga sources and user-added servers leave it null.
  final NetworkGuard? networkGuard;
  final ChallengeNotes notes;
  final Duration timeout;
  final int maxRedirects;

  /// A body cap; null for none.
  final int? maxBytes;
  final RateLimiter _rateLimiter;

  /// Sends [request] and returns the whole response.
  ///
  /// [fetch] adds the headers a browser would send for that kind of request. [extraCookies] override stored ones and
  /// are stored for the request's host (upstream's `addCookie`, for script cookie rules). [rateLimit] is an extra
  /// limiter to wait for. With [ensureSuccess] (the default) a status outside 200–299 throws
  /// [HttpStatusException].
  Future<SourceHttpResponse> send(
    SourceHttpRequest request, {
    JsFetch? fetch,
    List<(String, String)> extraCookies = const [],
    RateLimiter? rateLimit,
    bool ensureSuccess = true,
  }) async {
    final url = request.url;
    if (!url.hasScheme || url.host.isEmpty) throw HttpInvalidUrlException(url.toString());
    await networkGuard?.check(url);
    await _rateLimiter.acquire(url);
    await rateLimit?.acquire(url);
    if (extraCookies.isNotEmpty) cookies.setAll(extraCookies, domain: url.host);

    final headers = {...request.headers};
    if (fetch != null) {
      fetch.apply(
        JsHttpRequest(url: url, method: request.method, headers: headers),
        site: site,
        acceptLanguage: acceptLanguage,
      );
    }
    final prepared = request.copyWith(headers: prepare(url, headers, overriding: extraCookies));
    final host = url.host;

    var triedBrowser = false;
    if (BrowserRoute.startsInBrowser(host, routing: browserRouting, hasTransport: browserTransport != null)) {
      triedBrowser = true;
      final response = await _sendInBrowser(prepared);
      if (response != null) return _finish(response, ensureSuccess);
    }

    var response = await perform(prepared);
    final challenged = CloudflareChallenge.isChallenge(response.status, response.headers, response.bytes);
    if (triedBrowser && !challenged) browserRouting?.unroute(host);

    if (challenged) {
      if (challengeSolver == null) {
        notes.record(
          host: host,
          hadClearance: (prepared.header('Cookie') ?? '').contains('${CloudflareChallenge.clearanceCookie}='),
          browserUserAgent: browserUserAgents?.userAgent(host) != null,
        );
      }
      final retries = BrowserRoute.retriesInBrowser(
        host,
        userAgents: browserUserAgents,
        hasTransport: browserTransport != null,
      );
      if (!triedBrowser && retries) {
        final viaBrowser = await _sendInBrowser(prepared);
        if (viaBrowser != null) {
          browserRouting?.route(host);
          return _finish(viaBrowser, ensureSuccess);
        }
      }
      response = await _solveChallenge(request.copyWith(headers: headers), extraCookies);
    }
    return _finish(response, ensureSuccess);
  }

  Future<SourceHttpResponse> get(
    Uri url, {
    Map<String, String> headers = const {},
    JsFetch? fetch,
    bool ensureSuccess = true,
  }) =>
      send(SourceHttpRequest(url: url, headers: headers), fetch: fetch, ensureSuccess: ensureSuccess);

  Future<SourceHttpResponse> post(
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
    String? contentType,
    bool ensureSuccess = true,
  }) =>
      send(
        SourceHttpRequest(
          url: url,
          method: 'POST',
          headers: {...headers, 'Content-Type': ?contentType},
          body: body,
        ),
        ensureSuccess: ensureSuccess,
      );

  /// POSTs [fields] as `application/x-www-form-urlencoded`, in order.
  Future<SourceHttpResponse> postForm(
    Uri url, {
    Map<String, String> headers = const {},
    required List<(String, String)> fields,
    bool ensureSuccess = true,
  }) =>
      post(
        url,
        headers: headers,
        body: utf8.encode([for (final (k, v) in fields) '${formEncode(k)}=${formEncode(v)}'].join('&')),
        contentType: 'application/x-www-form-urlencoded',
        ensureSuccess: ensureSuccess,
      );

  /// Default headers, the browser's User-Agent for the host, and the `Cookie` header: stored cookies, overridden by a
  /// `Cookie` header already on the request, overridden in turn by cookie rules and [overriding].
  Map<String, String> prepare(Uri url, Map<String, String> headers, {List<(String, String)> overriding = const []}) {
    final out = {...headers};
    bool has(String name) => out.keys.any((k) => k.toLowerCase() == name.toLowerCase());
    if (!has('User-Agent')) {
      final browser = browserUserAgents?.userAgent(url.host);
      if (browser != null) out['User-Agent'] = browser;
    }
    for (final MapEntry(:key, :value) in defaultHeaders.entries) {
      if (!has(key)) out[key] = value;
    }
    final pairs = <String, String>{};
    for (final cookie in cookies.cookiesFor(url)) {
      pairs.putIfAbsent(cookie.name, () => cookie.value);
    }
    final existingKey = out.keys.where((k) => k.toLowerCase() == 'cookie').firstOrNull;
    if (existingKey != null) {
      for (final part in out.remove(existingKey)!.split(';')) {
        final eq = part.indexOf('=');
        final name = (eq < 0 ? part : part.substring(0, eq)).trim();
        if (name.isNotEmpty) pairs[name] = eq < 0 ? '' : part.substring(eq + 1).trim();
      }
    }
    for (final rule in cookieRules) {
      if (!rule.appliesTo(url)) continue;
      final values = rule.cookies();
      cookies.setAll(values.entries.map((e) => (e.key, e.value)), domain: rule.domain);
      pairs.addAll(values);
      break;
    }
    for (final (name, value) in overriding) {
      pairs[name] = value;
    }
    if (pairs.isNotEmpty) out['Cookie'] = [for (final e in pairs.entries) '${e.key}=${e.value}'].join('; ');
    return out;
  }

  /// One exchange with redirects followed (each hop guarded, cookies stored and re-attached), within [timeout].
  Future<SourceHttpResponse> perform(SourceHttpRequest request) {
    final cancel = CancelToken();
    final limit = request.timeout ?? timeout;
    return _perform(request, cancel).timeout(
      limit,
      onTimeout: () {
        cancel.cancel('timeout');
        throw TimeoutException(currentL10n().coreNoAnswerFrom(request.url.host), limit);
      },
    );
  }

  Future<SourceHttpResponse> _perform(SourceHttpRequest request, CancelToken cancel) async {
    var url = request.url;
    var method = request.method;
    var body = request.body;
    final headers = {...request.headers};
    for (var hop = 0;; hop++) {
      if (hop > 0) await networkGuard?.check(url);
      final response = await _dio.requestUri<ResponseBody>(
        url,
        cancelToken: cancel,
        data: body == null ? null : Uint8List.fromList(body),
        options: Options(
          method: method,
          headers: headers,
          followRedirects: false,
          validateStatus: (_) => true,
          responseType: ResponseType.stream,
        ),
      );
      final status = response.statusCode ?? 0;
      final setCookies = response.headers.map['set-cookie'] ?? const <String>[];
      cookies.saveFromResponse(url, setCookies);
      final responseHeaders = <String, String>{
        for (final MapEntry(:key, :value) in response.headers.map.entries)
          if (value.isNotEmpty && key.toLowerCase() != 'set-cookie') key.toLowerCase(): value.join(', '),
      };
      final location = responseHeaders['location'];
      if (request.followRedirects && const {301, 302, 303, 307, 308}.contains(status) && location != null) {
        await response.data?.stream.drain<void>();
        if (hop >= maxRedirects) throw const NetworkRefused('too many redirects');
        final next = url.resolve(location);
        if (status == 303 || ((status == 301 || status == 302) && method == 'POST')) {
          method = 'GET';
          body = null;
          headers.removeWhere((k, _) => k.toLowerCase() == 'content-type' || k.toLowerCase() == 'content-length');
        }
        if (JsFetch.origin(next) != JsFetch.origin(url)) {
          headers.removeWhere((k, _) => k.toLowerCase() == 'authorization');
        }
        // The cookie header was built for the old URL.
        headers.removeWhere((k, _) => k.toLowerCase() == 'cookie');
        final cookieHeader = cookies.header(next);
        if (cookieHeader.isNotEmpty) headers['Cookie'] = cookieHeader;
        url = next;
        continue;
      }
      return SourceHttpResponse(
        status: status,
        url: url,
        headers: responseHeaders,
        setCookies: setCookies,
        bytes: await _read(response.data),
      );
    }
  }

  Future<List<int>> _read(ResponseBody? body) async {
    if (body == null) return const [];
    final out = BytesBuilder(copy: false);
    await for (final chunk in body.stream) {
      out.add(chunk);
      final cap = maxBytes;
      if (cap != null && out.length > cap) throw const HttpTooLargeException();
    }
    return out.takeBytes();
  }

  /// Solves a check in the browser once, then retries (J2K's interceptor). Without a solver the check is the answer.
  Future<SourceHttpResponse> _solveChallenge(SourceHttpRequest request, List<(String, String)> extraCookies) async {
    final url = request.url;
    final solver = challengeSolver;
    if (solver == null) throw HttpChallengeException(url, notes.note(url.host));
    cookies.remove(CloudflareChallenge.clearanceCookie, url);
    final userAgent = request.header('User-Agent') ?? defaultHeaders['User-Agent'] ?? '';
    final solved = await solver.solve(url, userAgent: userAgent, cookies: cookies, userAgents: browserUserAgents);
    if (!solved) throw HttpChallengeException(url, notes.note(url.host));
    final retry = await perform(request.copyWith(headers: prepare(url, request.headers, overriding: extraCookies)));
    if (CloudflareChallenge.isChallenge(retry.status, retry.headers, retry.bytes)) {
      throw HttpChallengeException(url, notes.note(url.host));
    }
    return retry;
  }

  /// Sends [prepared] from inside the in-app browser; null when the browser could not make the request at all.
  /// Throws [HttpChallengeException] when the browser is challenged too.
  Future<SourceHttpResponse?> _sendInBrowser(SourceHttpRequest prepared) async {
    final transport = browserTransport;
    if (transport == null) return null;
    final url = prepared.url;
    final host = url.host;
    try {
      final response = await transport.send(BrowserRequest(
        url: url,
        method: prepared.method,
        headers: BrowserRoute.browserHeaders(prepared.headers),
        body: prepared.body,
        origins: BrowserRoute.origins(url, site),
        referrer: prepared.header('Referer'),
        userAgent: browserUserAgents?.userAgent(host),
        timeout: prepared.timeout ?? timeout,
      ));
      if (CloudflareChallenge.isChallengeResponse(response.status, response.headers)) {
        notes.recordBrowserFetch(host: host, outcome: 'challenged in the browser too');
        throw HttpChallengeException(url, notes.note(host));
      }
      notes.recordBrowserFetch(host: host);
      return SourceHttpResponse(status: response.status, url: response.url, headers: response.headers, bytes: response.body);
    } on BrowserTransportException catch (e) {
      if (e.kind == BrowserFailure.challenge) {
        notes.recordBrowserFetch(host: host, outcome: "the browser's page is challenged");
        throw HttpChallengeException(url, notes.note(host));
      }
      notes.recordBrowserFetch(host: host, outcome: e.toString());
      return null;
    }
  }

  SourceHttpResponse _finish(SourceHttpResponse response, bool ensureSuccess) {
    if (ensureSuccess && !response.isSuccessful) throw HttpStatusException(response.status, response.url);
    return response;
  }

  /// `application/x-www-form-urlencoded` as OkHttp's `FormBody`: ASCII letters, digits and `-._*` stay, space is `+`.
  static String formEncode(String text) {
    final out = StringBuffer();
    for (final byte in utf8.encode(text)) {
      final c = String.fromCharCode(byte);
      if (RegExp(r'[A-Za-z0-9\-._*]').hasMatch(c)) {
        out.write(c);
      } else if (byte == 0x20) {
        out.write('+');
      } else {
        out.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
      }
    }
    return out.toString();
  }
}

/// Cookies added to every request for [domain] and its subdomains (keiyoushi's `addCookie`). [cookies] is read on
/// each request, so values can come from settings.
class CookieRule {
  CookieRule({required this.domain, required this.cookies});

  CookieRule.fixed({required String domain, required Map<String, String> values})
      : this(domain: domain, cookies: () => values);

  final String domain;
  final Map<String, String> Function() cookies;

  bool appliesTo(Uri url) => url.host == domain || url.host.endsWith('.$domain');
}
