part of '../channel_messages_provider.dart';

// Channel history keeps partial reply evidence; full threads stay route-scoped.
const _maxCachedRepliesPerRoot = 256;
const _maxCachedReplies = 2048;

extension _ChannelHistoryPagination on ChannelMessagesNotifier {
  Future<ChannelWindowPage> _fetchWindowPage(
    RelaySessionNotifier session,
    ChannelPageCursor? cursor,
  ) async {
    final events = await session.queryRelay([_channelWindowFilter(cursor)]);
    return parseChannelWindowResponse(events, channelId, cursor);
  }

  List<NostrEvent> _boundedReplies(Iterable<NostrEvent> events) {
    final sorted = events.toList()
      ..sort((a, b) => compareThreadRepliesChronologically(b, a));
    final counts = <String?, int>{};
    final seen = <String>{};
    final retained = <NostrEvent>[];
    for (final event in sorted) {
      if (!seen.add(event.id)) continue;
      final root = event.threadReference.rootId;
      final count = counts[root] ?? 0;
      if (count >= _maxCachedRepliesPerRoot) continue;
      retained.add(event);
      counts[root] = count + 1;
      if (retained.length == _maxCachedReplies) break;
    }
    return retained;
  }

  List<NostrEvent> _boundEventReplies(List<NostrEvent> events) {
    if (flatTimeline) return events;
    final replies = events.where(
      (event) =>
          EventKind.channelTimelineContentKinds.contains(event.kind) &&
          event.threadReference.parentId != null,
    );
    final retained = _boundedReplies(replies).map((event) => event.id).toSet();
    _reconcileEvictedReplies(replies, retained);
    return events
        .where(
          (event) =>
              !EventKind.channelTimelineContentKinds.contains(event.kind) ||
              event.threadReference.parentId == null ||
              retained.contains(event.id),
        )
        .toList();
  }

  Future<(List<NostrEvent>, List<NostrEvent>)> _fetchNewestHistory(
    RelaySessionNotifier session,
    int initVersion,
  ) async {
    if (flatTimeline) {
      _usingChannelWindow = false;
      final history = await session.fetchHistory(
        NostrFilters.messages(channelId),
      );
      history.sort(compareChannelTimelineEventsChronologically);
      return (history, history.reversed.toList());
    }
    try {
      _initialWindowQueryInFlight = true;
      final pageVersion = ++_threadQuerySerial;
      final wireEvents = await session.queryRelay([_channelWindowFilter(null)]);
      if (!_isCurrentInit(initVersion)) {
        return const (<NostrEvent>[], <NostrEvent>[]);
      }
      final page = parseChannelWindowResponse(wireEvents, channelId, null);
      _initialWindowQueryInFlight = false;
      _windowStore = replaceNewestChannelWindow(
        _windowStore,
        page,
        retainLiveSummaryRootIds: _liveSummaryRootsDuringInitialWindowQuery,
      );
      _reconnectSummaries = const {};
      _liveSummaryRootsDuringInitialWindowQuery.clear();
      _pruneOffWindowReplies();
      _usingChannelWindow = true;
      _reconcilePageSummaries(page, pageVersion);
      _reachedOldest = !channelWindowHasMore(_windowStore);
      return (_windowEvents(), wireEvents);
    } catch (error) {
      if (!_isCurrentInit(initVersion)) rethrow;
      _initialWindowQueryInFlight = false;
      _liveSummaryRootsDuringInitialWindowQuery.clear();
      // Legacy history would re-run the timed-out work another way.
      // An access refusal must reach the outer cache-clearing handler. A
      // second transport cannot turn that refusal into a transient failure.
      if (isRelayDeadlineError(error) || isRelayChannelAccessDenied(error)) {
        rethrow;
      }
      debugPrint(
        '[ChannelMessagesNotifier] channel window unavailable for $channelId, falling back to WS history: $error',
      );
      _usingChannelWindow = false;
      // The same first page the window asks for, not the flat default.
      final history = await session.fetchHistory(
        NostrFilters.messages(
          channelId,
          limit: _channelWindowFilter(null).limit,
        ),
      );
      history.sort(compareChannelTimelineEventsChronologically);
      return (history, history.reversed.toList());
    }
  }

  NostrFilter _channelWindowFilter(ChannelPageCursor? cursor) => NostrFilter(
    kinds: EventKind.channelWindowPageKinds,
    tags: {
      '#h': [channelId],
    },
    limit: 50,
    until: cursor?.createdAt,
    extensions: {
      'top_level': true,
      'include_summaries': true,
      'include_aux': true,
      if (cursor != null) 'before_id': cursor.eventId,
    },
  );

  Future<bool> _fetchOlder() async {
    if (_reachedOldest || _initInFlight || _accessDenial != null) return false;
    final initVersion = _initVersion;

    final session = _summarySession;
    if (_usingChannelWindow) {
      final cursor = channelWindowNextCursor(_windowStore);
      if (cursor == null) {
        _reachedOldest = true;
        return false;
      }
      try {
        final pageVersion = ++_threadQuerySerial;
        final page = await _fetchWindowPage(session, cursor);
        if (!_isCurrentInit(initVersion)) return false;
        _windowStore = appendOlderChannelWindow(_windowStore, page);
        _reconcilePageSummaries(page, pageVersion);
        _reachedOldest = !channelWindowHasMore(_windowStore);
        final flattened = _withDeepLinkEvents(_windowEvents());
        _lastKnownMessages = flattened;
        _reconcileRetainedSummaryPayloads(page.rows.map((row) => row.event));
        _historyState = AsyncData(flattened);
        unawaited(_fillNotices());
        return page.rows.isNotEmpty || page.aux.isNotEmpty;
      } catch (error) {
        debugPrint(
          '[ChannelMessagesNotifier] failed to fetch older channel window page for $channelId: $error',
        );
        return false;
      }
    }

    // Retained notification targets are isolated rows, not a history page.
    final oldest = _legacyHistoryCursor;
    if (oldest == null) return false;
    final older = await session.fetchHistory(
      NostrFilters.messages(
        channelId,
        limit: 100,
        until: oldest.createdAt,
        beforeId: oldest.eventId,
      ),
    );
    if (!_isCurrentInit(initVersion)) return false;
    if (older.isEmpty) {
      _reachedOldest = true;
      return false;
    }
    final preceding =
        older.where((event) => isOlderThanChannelCursor(event, oldest)).toList()
          ..sort(compareChannelTimelineEventsChronologically);
    if (preceding.isEmpty) return false;
    _legacyHistoryCursor = _nextCursor(preceding, oldest, 'Channel history');
    final currentIds = _historyState.value?.map((e) => e.id).toSet() ?? {};
    final deduped = preceding.where((e) => !currentIds.contains(e.id)).toList();
    // Advance even when a page consists entirely of previously retained rows.
    _historyState = _historyState.whenData((events) {
      final merged = [...deduped, ...events];
      merged.sort(compareChannelTimelineEventsChronologically);
      _lastKnownMessages = merged;
      return merged;
    });
    return true;
  }
}
