part of 'player_model.dart';

/// Episodes, streams and failover.
extension PlayerModelStreams on PlayerModel {
  /// Plays [target]: writes the old episode's progress, resolves streams and opens the best one at the resume
  /// position (or [startMs]).
  Future<void> play(PlayerEpisode target, {int? startMs}) async {
    if (target.id != episode.id || phase != PlayerPhase.resolving) persistProgress(force: true);
    if (target.id != episode.id) {
      session.callbacks.onEpisodeLeft?.call(episode, watchedFired);
      carryP2PToNextEpisode();
    }
    loadToken += 1;
    final token = loadToken;
    resetEpisodeState(target);
    playRequested = true;
    session.callbacks.onEpisodeChange?.call(target);
    changed();
    // A downloaded copy plays first, without asking the source: Play works in airplane mode. A stream picked by hand
    // for this episode plays instead.
    final local = picksStream(target) ? null : session.localCopy?.call(target.id);
    if (local != null) {
      streams = [RankedStream(stream: local, supported: true)];
      final resume = startMs ?? resumePosition(target);
      await load(local, atMs: resume, resumed: startMs == null && resume > 0);
      return;
    }
    if (!await cellularGate(target, startMs)) return;
    if (token != loadToken) return;
    final List<MediaStream> resolved;
    try {
      resolved = await streamsFor(target).timeout(Duration(seconds: resolveSeconds.round()));
    } on Object catch (error) {
      if (token != loadToken) return;
      if (activeLock != null) {
        sourceLockFailed();
        return;
      }
      await askFallback(token, startMs ?? resumePosition(target), error);
      return;
    }
    if (token != loadToken) return;
    streams = rank(resolved);
    if (resolved.isNotEmpty) addFallbackStreams();
    final picked = picksStream(target)
        ? streams.where((s) => s.stream.url == session.pinnedStreamUrl).firstOrNull
        : null;
    final lock = activeLock;
    final first = picked ?? streams.where(canStartFirst).firstOrNull;
    if (first == null) {
      if (lock != null) {
        sourceLockFailed();
        return;
      }
      await askFallback(token, startMs ?? resumePosition(target), null);
      return;
    }
    announceKindFallback(first.stream);
    final resume = startMs ?? resumePosition(target);
    await load(first.stream, atMs: resume, resumed: startMs == null && resume > 0);
  }

  /// Whether [target] is the episode a stream was picked for (Where to watch, the long-press list): the session's
  /// start episode with `pinnedStreamUrl`.
  bool picksStream(PlayerEpisode target) => session.pinnedStreamUrl != null && target.id == session.startEpisodeId;

  void playNext() {
    final next = nextEpisode;
    if (next != null) unawaited(play(next));
  }

  void playPrevious() {
    final previous = previousEpisode;
    if (previous != null) unawaited(play(previous));
  }

  PlayerEpisode? computeNextEpisode() {
    if (!session.showsEpisodes) return null;
    final next = NextEpisodeRule.next(
      '${episode.id}',
      [for (final e in episodes) e.candidate],
      skipFiller: settings.skipFillerOnAutoplay,
    );
    if (next == null) return null;
    return episodes.where((e) => '${e.id}' == next.id).firstOrNull;
  }

  /// The failover order: the ranker's keys (the remembered stream label first), with dead mirrors last.
  List<RankedStream> rank(List<MediaStream> list) {
    final health = deps.mirrorHealth;
    var ordered = FailoverOrder.order(StreamRanker.rank(list, streamPreferences), (s) => health.isDead(s.url));
    ordered = torrentsLast(ordered);
    // The next episode: the provider and kind the last one played on first (`SameSourceRule`).
    ordered = preferringCarriedSource(ordered);
    // "Continue with last source": that source's streams (P2P too) first (they are all that is tried until something
    // plays).
    final lock = activeLock;
    if (lock != null) {
      bool own(RankedStream r) => StreamProvider.matches(r.stream.label, lock);
      ordered = [...ordered.where(own), ...ordered.where((r) => !own(r))];
    }
    final pinned = session.pinnedStreamUrl;
    if (picksStream(episode) && pinned != null) {
      final index = ordered.indexWhere((r) => r.stream.url == pinned);
      if (index > 0) ordered = [ordered[index], ...ordered.sublist(0, index), ...ordered.sublist(index + 1)];
    }
    return ordered;
  }

  StreamPreferences get streamPreferences => StreamPreferences(
    kind: wantedKind,
    rememberedLabel: streamMemory.label(session.mediaId),
    quality: settings.defaultQualityFor(cellular: lastCellular),
    // Always AVPlayer skips MKV (iOS `settings.engine.supportsMKV`).
    supportsMkv: settings.engine.supportsMkv,
  );

  /// Opens [stream] at [atMs], through the loopback proxy when the engine needs it for headers.
  Future<void> load(MediaStream stream, {required int atMs, bool resumed = false}) async {
    if (isOfferUrl(stream.url)) {
      await loadOffer(stream, atMs: atMs, resumed: resumed);
      return;
    }
    loadToken += 1;
    final token = loadToken;
    triedStreams = {...triedStreams, stream.url};
    if (!(offers?.isStarted(stream.url) ?? false)) activeOfferUrl = null;
    // A torrent the player moved away from is removed (with its data) now.
    offers?.keepOnly(stream.url);
    activeStream = stream;
    streamStarted = false;
    phase = PlayerPhase.loading;
    isBuffering = false;
    audioApplied = false;
    pendingStartMs = atMs;
    resumeVerified = atMs <= 0;
    resumedAtMs = null;
    announceResume = resumed;
    reportedDurationMs = 0;
    _engineReady = false;
    _hadError = false;
    _last = const PlayerState();
    _awaitingEngineReset = true;
    changed();
    final args = await makeArgs(stream, atMs);
    if (token != loadToken) return;
    if (args == null) {
      streamFailed(currentL10n().mediaStreamAddressInvalid);
      return;
    }
    loadTracks(stream, token);
    startWatchdog(token);
    watchTorrentStatus();
    try {
      await engine.open(args);
    } on Object catch (error) {
      if (token == loadToken) streamFailed('$error');
      return;
    }
    if (token != loadToken) return;
    if (!playRequested) unawaited(engine.pause());
    if (rate != 1) unawaited(engine.setRate(rate));
    unawaited(engine.setSubtitleStyle(settings.subtitleStyle));
    syncEngineSubtitleTiming();
    if (volumeBoost > 1) unawaited(engine.setVolume(100 * volumeBoost));
  }

  Future<PlayerArgs?> makeArgs(MediaStream stream, int atMs) async {
    final uri = Uri.tryParse(stream.url);
    if (uri == null || stream.url.trim().isEmpty) return null;
    var url = stream.url;
    final cap = quality.isAuto ? null : quality.bandwidth;
    final waitsForPeers = deps.offers?.isTorrent(stream.url) ?? false;
    // Engines that can't send headers on every request get the loopback proxy; so does a downloaded HLS copy when
    // the engine can't read file playlists itself.
    if (engine.needsHeaderProxy && (stream.headers.isNotEmpty || (uri.scheme == 'file' && stream.container == StreamContainer.hls))) {
      try {
        final proxy = deps.proxyUrl ?? LoopbackProxy.shared.urlFor;
        url = (await proxy(uri, stream.headers)).toString();
        return PlayerArgs(
          url: url,
          title: session.title,
          subtitle: episode.subtitle,
          start: Duration(milliseconds: atMs),
          maxBitrate: cap,
          waitsForPeers: waitsForPeers,
        );
      } on Object {
        // Fall through to a direct load.
      }
    }
    return PlayerArgs(
      url: url,
      headers: stream.headers,
      title: session.title,
      subtitle: session.showsEpisodes ? episode.subtitle : null,
      start: Duration(milliseconds: atMs),
      maxBitrate: cap,
      waitsForPeers: waitsForPeers,
    );
  }

  /// Switches to another stream (a server, a quality) and keeps the position. Picking a sub or dub stream makes that
  /// the title's choice.
  void select(MediaStream stream) {
    if (stream == activeStream || stream.url == activeOfferUrl) return;
    final kind = SubDubChoice.effectiveKind(stream);
    if (session.kind == PlayerMediaKind.anime &&
        (kind == StreamKind.sub || kind == StreamKind.dub) &&
        !SubDubChoice.isMultiAudio(stream)) {
      rememberKind(kind);
    }
    final position = currentResumePoint;
    triedStreams = {};
    activeSheet = null;
    // Picked by hand in Sources: the viewer chose another source, the lock no longer applies.
    session.lockedSource = null;
    changed();
    unawaited(load(stream, atMs: position));
  }

  /// The source "Continue with last source" holds the player to, until something plays.
  String? get activeLock => everPlayed ? null : session.lockedSource;

  /// The locked source has nothing that starts: the player closes and the presenter opens Where to watch with
  /// "<source> couldn't play it", instead of moving on to another source.
  void sourceLockFailed() {
    final source = session.lockedSource;
    if (source == null) return;
    session.lockedSource = null;
    watchdogTimer?.cancel();
    stallTimer?.cancel();
    unawaited(engine.stop());
    session.callbacks.onSourceFailed?.call(episode, source);
    closeRequested = true;
    changed();
  }

  /// Sub/dub switch, from the player's quick switch: the title remembers it; a stream with both audio tracks changes
  /// track in place; otherwise a stream of that kind continues at the same position (asking the source again with the
  /// new category when the list has none).
  Future<void> switchKind(StreamKind kind) async {
    if (kind == currentKind) return;
    rememberKind(kind);
    if (audioTracksOfferBoth) {
      applyKindToAudio(kind);
      applyKindToSubtitles(kind);
      flash(SubDubChoice.title(kind));
      return;
    }
    final position = currentResumePoint;
    final match = streams.where((s) => s.supported && SubDubChoice.matchRank(s.stream, kind) == 0).firstOrNull;
    if (match != null) {
      activeSheet = null;
      triedStreams = {};
      await load(match.stream, atMs: position);
      return;
    }
    activeSheet = null;
    phase = PlayerPhase.loading;
    loadToken += 1;
    final token = loadToken;
    changed();
    List<MediaStream>? resolved;
    try {
      resolved = await resolveStreams(episode, notify: false);
    } on Object {
      resolved = null;
    }
    if (token != loadToken) return;
    if (resolved == null) {
      flash(currentL10n().mediaCouldNotSwitchTo(SubDubChoice.title(kind)));
      final current = activeStream;
      if (current != null) await load(current, atMs: position);
      return;
    }
    final ranked = rank(resolved);
    final found = ranked.where((s) => s.supported && SubDubChoice.matchRank(s.stream, kind) <= 1).firstOrNull;
    if (found == null) {
      flash(currentL10n().mediaKindNotAvailable(SubDubChoice.title(kind)));
      final current = activeStream;
      if (current != null) await load(current, atMs: position);
      return;
    }
    streams = ranked;
    triedStreams = {};
    await load(found.stream, atMs: position);
  }

  /// Where a reload should continue: the live position once something played, else where the load was headed.
  int get currentResumePoint => streamStarted ? enginePositionMs : (pendingStartMs > enginePositionMs ? pendingStartMs : enginePositionMs);

  // MARK: Failover

  void startWatchdog(int token) {
    stallTimer?.cancel();
    watchdogTimer?.cancel();
    final seconds = startDeadline(activeStream);
    lastStartDeadline = seconds;
    if (!autoTimers) return;
    watchdogTimer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      if (token == loadToken) watchdogExpired();
    });
  }

  /// The stream has not started in time.
  void watchdogExpired() {
    if (streamStarted) return;
    streamFailed(currentL10n().mediaStreamTooLong);
  }

  /// The engine gave up on the stream. For a torrent the engine's own reason ("Not enough free space…") says more
  /// than the player's.
  void engineFailed(String message) {
    final url = activeStream?.url;
    final source = offers;
    if (!isTorrentActive || url == null || source == null) {
      streamFailed(message);
      return;
    }
    final token = loadToken;
    unawaited(() async {
      String? reason;
      try {
        reason = (await source.status(url))?.error;
      } on Object {
        reason = null;
      }
      if (token == loadToken) streamFailed(reason ?? message);
    }());
  }

  /// The stream failover moves on to: the first one [canFailOver] allows.
  RankedStream? get nextCandidate => streams.where(canFailOver).firstOrNull;

  /// The active stream failed (or never started): the next untried stream takes over at the same position. When every
  /// stream failed, the fallback is asked once for more; with nothing left, the dead-end card shows only when nothing
  /// played this episode.
  void streamFailed(String message) {
    watchdogTimer?.cancel();
    stallTimer?.cancel();
    final active = activeStream;
    if (active != null && !isLocalStream(active)) deps.mirrorHealth.recordFailure(active.url, at: deps.now());
    torrentStatusTimer?.cancel();
    final position = currentResumePoint;
    final wasPlaying = streamStarted;
    // A torrent's own reason ("Needs a VPN", "Not enough free space…") is worth showing before moving on.
    final failedTorrent = isP2P(active);
    lastFailure = failedTorrent ? currentL10n().mediaP2PFailed(message) : message;
    lastFailureWasP2P = failedTorrent;
    // No peers: the same torrent once more, then the add-on's next one (`P2PRetryRule`). Only once the add-on is done,
    // failover leaves P2P (no other torrent on its own).
    if (failedTorrent) {
      if (continueP2P(message, position)) return;
      p2pFailed = true;
    }
    final next = nextCandidate;
    if (next == null) {
      if (activeLock != null) {
        sourceLockFailed();
        return;
      }
      if (!canAskFallback && addonFuture == null) {
        exhausted(message);
        return;
      }
      if (failedTorrent) announce(currentL10n().mediaP2PFailedLooking(message));
      final token = loadToken;
      unawaited(askFallback(token, position, PlaybackFailure(message)));
      return;
    }
    final name = next.stream.label ?? next.stream.quality ?? currentL10n().mediaAnotherStream;
    final pinned = session.pinnedStreamUrl;
    final pickFailed = !wasPlaying && pinned != null && (active?.url == pinned || activeOfferUrl == pinned);
    if (pickFailed) {
      // Never a silent swap for what the viewer picked: why, and what plays instead.
      announce(currentL10n().mediaPickedStreamFailed(message, name));
    } else if (failedTorrent) {
      announce(currentL10n().mediaP2PFailedTrying(message, name));
    } else {
      announce(wasPlaying ? currentL10n().mediaStreamDroppedTrying(name) : currentL10n().mediaTryingName(name));
    }
    unawaited(load(next.stream, atMs: position));
  }

  bool isLocalStream(MediaStream stream) => stream.url.startsWith('file:') || stream.url.startsWith('/');

  /// Once per load: the source's streams for a downloaded copy, and other add-ons that have the episode. New streams
  /// join the end of the list and the first of them plays; with none, the dead end.
  Future<void> askFallback(int token, int position, Object? reason) async {
    final message = reason is PlaybackFailure ? reason.message : reason?.toString();
    // The add-ons were already asked: what they answer is the last thing to try.
    final pending = addonFuture;
    if (pending != null) {
      phase = PlayerPhase.loading;
      changed();
      await pending;
      if (token != loadToken) return;
      final next = nextCandidate;
      if (next != null) {
        announce(tryingLine(next.stream));
        await load(next.stream, atMs: position);
      } else {
        finishWithoutStreams(message);
      }
      return;
    }
    if (!canAskFallback) {
      finishWithoutStreams(message);
      return;
    }
    fallbackAsked = true;
    final target = episode;
    final extra = <MediaStream>[];
    final playedLocal = streams.any((s) => isLocalStream(s.stream));
    final timeout = Duration(seconds: resolveSeconds.round());
    if (playedLocal) {
      try {
        extra.addAll(await session.resolve(target).timeout(timeout));
      } on Object {
        // The source is out of reach (offline): nothing to add.
      }
    }
    final fallback = session.fallback;
    if (fallback != null) {
      try {
        extra.addAll(await fallback(target).timeout(timeout));
      } on Object {
        // The fallback add-ons found nothing.
      }
    }
    if (token != loadToken || target.id != episode.id) return;
    streams = torrentsLast(
      FailoverOrder.appending(extra, streams, streamPreferences, (s) => deps.mirrorHealth.isDead(s.url)),
    );
    final next = nextCandidate;
    if (next == null) {
      finishWithoutStreams(message);
      return;
    }
    announce(tryingLine(next.stream));
    await load(next.stream, atMs: position);
  }

  /// "Trying X…", after the last failure's reason when it was a torrent's ("P2P failed: … · trying X…").
  String tryingLine(MediaStream stream) {
    final name = stream.label ?? stream.quality ?? currentL10n().mediaAnotherStream;
    final last = lastFailure;
    if (last != null && lastFailureWasP2P) return currentL10n().mediaFailureThenTrying(last, name);
    return currentL10n().mediaTryingName(name);
  }

  /// Anime (the add-ons' streams) and live lookups: more streams join the list while the first one starts, so Sources
  /// offers them and failover reaches them. It is this load's one fallback lookup (`askFallback` waits for it).
  void addFallbackStreams() {
    final fallback = session.fallback;
    if (fallback == null ||
        !(session.kind == PlayerMediaKind.anime || session.fallbackJoinsAtStart) ||
        fallbackAsked) {
      return;
    }
    fallbackAsked = true;
    searchingMore = true;
    final target = episode;
    final token = loadToken;
    late final Future<void> run;
    run = () async {
      try {
        final extra = await fallback(target).timeout(Duration(seconds: resolveSeconds.round()));
        if (token != loadToken || target.id != episode.id) return;
        streams = torrentsLast(
          FailoverOrder.appending(extra, streams, streamPreferences, (s) => deps.mirrorHealth.isDead(s.url)),
        );
      } on Object {
        // Nothing more to add.
      } finally {
        if (identical(addonFuture, run)) addonFuture = null;
        if (token == loadToken) searchingMore = false;
        changed();
      }
    }();
    addonFuture = run;
    changed();
  }

  bool get canAskFallback =>
      !fallbackAsked && (session.fallback != null || streams.any((s) => isLocalStream(s.stream)));

  /// "None of the streams would play." plus the last reason (the dead end's reason).
  static String allFailed(String? last) {
    final base = PlaybackFailure.allStreamsFailed.message;
    if (last == null || last.isEmpty || last == base) return base;
    return '$base $last';
  }

  void finishWithoutStreams(String? message) {
    if (streams.any((s) => s.supported)) {
      exhausted(message ?? PlaybackFailure.allStreamsFailed.message);
    } else if (message != null) {
      phase = PlayerPhase.failed;
      failureMessage = message;
      changed();
    } else {
      phase = PlayerPhase.failed;
      failureMessage = PlaybackFailure.noStreams.message;
      changed();
    }
  }

  /// A stream started: its host is healthy again, and the title remembers it (not a downloaded copy).
  /// A torrent's provider (the add-on) is remembered too, with what the stream was (P2P, quality, size): the next
  /// episode and Continue with last source prefer the same.
  void streamPlayed(MediaStream stream) {
    if (isLocalStream(stream)) return;
    final offerUrl = activeOfferUrl;
    final offer = offerUrl == null ? null : streams.where((s) => s.stream.url == offerUrl).firstOrNull?.stream;
    final trait = traitOf(offer ?? stream);
    if (trait != null) {
      lastPlayedTrait = trait;
      streamMemory.rememberTrait(trait, mediaId: session.mediaId);
    }
    if (offers?.isTorrent(stream.url) ?? false) {
      streamMemory.remember(lastPlayedTrait?.provider, mediaId: session.mediaId);
      return;
    }
    deps.mirrorHealth.recordSuccess(stream.url);
    streamMemory.remember(stream.label, mediaId: session.mediaId);
  }

  void bufferingChanged(bool buffering) {
    isBuffering = buffering;
    stallTimer?.cancel();
    changed();
    if (!buffering || !streamStarted || !autoTimers) return;
    final token = loadToken;
    final seconds = isTorrentActive && stallSeconds < PlayerModelP2P.torrentStallSeconds
        ? PlayerModelP2P.torrentStallSeconds
        : stallSeconds;
    stallTimer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      if (token == loadToken) stallExpired();
    });
  }

  /// Still buffering after [stallSeconds]: the stream counts as failed, and the next one continues here.
  void stallExpired() {
    if (!isBuffering || !streamStarted) return;
    streamFailed(currentL10n().mediaStreamStalled);
  }

  void exhausted(String message) {
    if (everPlayed) {
      phase = PlayerPhase.paused;
      isPlaying = false;
      playRequested = false;
      isBuffering = false;
      dropNotice();
      flash(currentL10n().mediaPlaybackFailed(message));
      showControls();
    } else {
      // With one stream its own reason says more; with several, the last one's reason follows.
      final single = streams.where((s) => s.supported).length <= 1;
      phase = PlayerPhase.failed;
      failureMessage = single ? message : allFailed(lastFailure ?? message);
      dropNotice();
    }
    changed();
  }

  /// Ended with more than this left of the reported length: dropped, not finished.
  static const earlyEndMarginMs = 30000;
  static const earlyEndReloadLimit = 2;

  static bool endedEarly({required int positionMs, required int reportedDurationMs}) =>
      reportedDurationMs > 0 && positionMs < reportedDurationMs - earlyEndMarginMs;

  /// An end the engine reported well before the stream's length: the connection dropped, so it isn't the episode's
  /// end. The same stream opens again where it stopped, twice at most; after that it counts as failed and the next
  /// stream takes over. False: a real end.
  bool reloadAfterEarlyEnd() {
    final stream = activeStream;
    if (stream == null || isLocalStream(stream)) return false;
    final position = [clock.positionMs, enginePositionMs, positionMs].reduce((a, b) => a > b ? a : b);
    if (!endedEarly(positionMs: position, reportedDurationMs: reportedDurationMs)) return false;
    final reloads = earlyEndReloads[stream.url] ?? 0;
    if (reloads >= earlyEndReloadLimit) {
      streamFailed(currentL10n().mediaStreamEndedEarly);
      return true;
    }
    earlyEndReloads[stream.url] = reloads + 1;
    flash(currentL10n().mediaStreamDroppedReconnecting);
    unawaited(load(stream, atMs: position));
    return true;
  }

  /// From the dead-end card or the error toast: everything is tried again from the top.
  void retry() {
    triedStreams = {};
    fallbackAsked = false;
    p2pFailed = false;
    p2pAttempts = P2PAttempts();
    kindOverride = null;
    final position = currentResumePoint;
    unawaited(play(episode, startMs: position));
  }

  void resetEpisodeState(PlayerEpisode target) {
    unawaited(engine.stop());
    episode = target;
    phase = PlayerPhase.resolving;
    failureMessage = null;
    isPlaying = false;
    isBuffering = false;
    streams = [];
    activeStream = null;
    triedStreams = {};
    fallbackAsked = false;
    addonFuture = null;
    searchingMore = false;
    activeOfferUrl = null;
    stallTimer?.cancel();
    torrentStatusTimer?.cancel();
    torrentStatus = null;
    p2pFailed = false;
    p2pAttempts = P2PAttempts();
    lastFailure = null;
    lastFailureWasP2P = false;
    dropNotice();
    everPlayed = false;
    streamStarted = false;
    positionMs = 0;
    durationMs = target.durationMs;
    clock.update(position: 0, buffered: 0, duration: target.durationMs);
    _resetTracks();
    resetProgressState();
    nextEpisode = computeNextEpisode();
    cancelUpNext();
    showNextPill = false;
    skipPill = null;
    skipUndo = null;
    prefetchFired = false;
    reportedDurationMs = 0;
    earlyEndReloads.clear();
    resetSubtitleState();
  }

  void _resetTracks() {
    qualities = [];
    quality = PlayerQuality.auto;
    audioOptions = [];
    selectedAudioId = null;
    subtitleTracks = [];
    selectedSubtitle = null;
    cues = null;
    skips = [];
    firedSkipStarts.clear();
  }

  // MARK: Cellular

  /// Whether [target] may stream now; otherwise asks (or refuses) per Settings > Watching.
  Future<bool> cellularGate(PlayerEpisode target, int? startMs) async {
    if (cellularAllowed) return true;
    final expensive = await platform.network.isExpensive();
    lastCellular = expensive;
    if (!expensive) return true;
    switch (settings.cellularPolicy) {
      case CellularPolicy.always:
        return true;
      case CellularPolicy.never:
        phase = PlayerPhase.failed;
        failureMessage = currentL10n().mediaCellularOff;
        changed();
        return false;
      case CellularPolicy.ask:
        cellularPrompt = CellularPrompt(episode: target, startMs: startMs);
        changed();
        return false;
    }
  }

  void answerCellular({required bool allow}) {
    final prompt = cellularPrompt;
    if (prompt == null) return;
    cellularPrompt = null;
    if (!allow) {
      phase = PlayerPhase.failed;
      failureMessage = currentL10n().mediaNotStreamingCellular;
      changed();
      return;
    }
    cellularAllowed = true;
    changed();
    unawaited(play(prompt.episode, startMs: prompt.startMs));
  }

  // MARK: Prefetch

  /// The prefetched list when there is one (used once), else the source.
  Future<List<MediaStream>> streamsFor(PlayerEpisode target) async {
    final cached = prefetched.remove(target.id);
    if (cached != null && cached.isNotEmpty) return cached;
    return resolveStreams(target);
  }

  /// At 85% the next episode's streams are resolved, and its best HLS playlist fetched so the connection is warm.
  void prefetchIfNeeded(int position) {
    final next = nextEpisode;
    if (next == null ||
        !PrefetchRule.shouldPrefetch(
          positionMs: position,
          durationMs: durationMs,
          fired: prefetchFired,
          hasNext: true,
        )) {
      return;
    }
    prefetchFired = true;
    unawaited(() async {
      try {
        final list = await resolveStreams(next, notify: false);
        if (list.isEmpty || nextEpisode?.id != next.id) return;
        prefetched[next.id] = list;
        final best = rank(list).where((s) => s.supported).firstOrNull?.stream;
        if (best == null || best.container != StreamContainer.hls) return;
        await download(best.url, best.headers);
      } on Object {
        // Prefetching is best effort.
      }
    }());
  }
}
