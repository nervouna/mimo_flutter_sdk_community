part of 'mimo_client.dart';

/// A text conversation created by [MimoClient.startChat].
///
/// Each request sends the retained turns, including assistant reasoning, to
/// the configured endpoint. History is held in memory only. Treat snapshots
/// and exports as sensitive and protect any copies you persist. Set
/// `maxHistoryTurns` to evict the oldest pairs or call [clear] between chats.
///
/// Only one turn can run at a time. Overlapping sends, [clear] and
/// [restoreHistory] throw [StateError] while a turn is active. Finish or
/// cancel streams before disposing the owning client. Sessions never close
/// the client and do not share history with each other.
///
/// Choice zero must have nonblank assistant text and `finish_reason: stop`.
/// A token limit (`finish_reason: length`) leaves the answer unfinished and
/// raises [MimoInvalidResponseException], even if some text was delivered.
class ChatSession {
  ChatSession._(
    this._client, {
    required String model,
    required String? system,
    required double? temperature,
    required int? maxCompletionTokens,
    required int? maxHistoryTurns,
  })  : _model = model,
        _system = system,
        _temperature = temperature,
        _maxCompletionTokens = maxCompletionTokens,
        _maxHistoryTurns = maxHistoryTurns;

  final MimoClient _client;
  final String _model;
  final String? _system;
  final double? _temperature;
  final int? _maxCompletionTokens;
  final int? _maxHistoryTurns;
  final _history = <OpenAIMessage>[];
  bool _busy = false;

  /// Read-only snapshot of completed pairs, excluding the system prompt.
  List<OpenAIMessage> get history => List.unmodifiable(_history);

  /// Drops all retained turns. Existing snapshots and options are unchanged.
  void clear() {
    _checkIdle();
    _history.clear();
  }

  /// Returns an independent JSON-compatible list including reasoning.
  List<Map<String, dynamic>> exportHistory() =>
      [for (final message in _history) message.toJson()];

  /// Replaces history from a decoded [exportHistory] list, keeping the newest
  /// pairs within the session limit. Throws [ArgumentError] without changing
  /// history for incomplete pairs, wrong roles or invalid text.
  void restoreHistory(Object? data) {
    _checkIdle();
    if (data is! List || data.length.isOdd) {
      throw ArgumentError('Expected a list of complete chat turns.');
    }
    final restored = <OpenAIMessage>[];
    for (final entry in data) {
      final role = restored.length.isEven ? 'user' : 'assistant';
      if (entry is! Map || entry['role'] != role) {
        throw ArgumentError('Expected alternating user and assistant roles.');
      }
      final content = entry['content'];
      final reasoning = entry['reasoning_content'];
      if (content is! String ||
          content.trim().isEmpty ||
          (reasoning != null && reasoning is! String)) {
        throw ArgumentError('Invalid chat history text.');
      }
      restored.add(OpenAIMessage(
        role: role,
        content: content,
        reasoningContent: reasoning as String?,
      ));
    }
    _history
      ..clear()
      ..addAll(restored);
    _trim();
  }

  void _trim() {
    final limit = _maxHistoryTurns;
    if (limit != null && _history.length ~/ 2 > limit) {
      _history.removeRange(0, _history.length - 2 * limit);
    }
  }

  void _checkIdle() {
    if (_busy) throw StateError('A chat turn is already in progress.');
  }

  OpenAIChatRequest _request(String message) => _client._textRequest(
        message,
        history: _history,
        model: _model,
        system: _system,
        temperature: _temperature,
        maxCompletionTokens: _maxCompletionTokens,
      );

  void _commit(String message, OpenAIChatResponse response) {
    final text = response.text;
    if (text == null || text.trim().isEmpty) {
      throw const MimoInvalidResponseException(
          'Chat choice 0 has no plain text content.');
    }
    final choice = response.choices.firstWhere((c) => c.index == 0);
    if (choice.message.role != 'assistant' || choice.finishReason != 'stop') {
      throw const MimoInvalidResponseException('Incomplete chat response.');
    }
    _history
      ..add(OpenAIMessage.user(message))
      ..add(OpenAIMessage.assistant(text,
          reasoningContent: choice.message.reasoningContent));
    _trim();
  }

  /// Sends a nonblank [message] and returns the full response with
  /// [OpenAIChatResponse.text]. Failures leave the previous turns intact.
  Future<OpenAIChatResponse> sendMessage(String message) async {
    _checkIdle();
    _busy = true;
    try {
      final response = await _client.chat(_request(message));
      _commit(message, response);
      return response;
    } finally {
      _busy = false;
    }
  }

  /// Streams choice zero text for a nonblank [message] on first listen.
  ///
  /// Listen once and consume through normal completion to commit the turn.
  /// Cancelling or breaking out of an await-for loop discards the turn.
  /// Deltas are provisional until the stream finishes successfully.
  Stream<String> sendMessageStream(String message) {
    _checkIdle();
    if (message.trim().isEmpty) throw ArgumentError('message cannot be blank.');

    // Forward synchronously so a pause or break on the last delta reaches
    // the source before its done event can commit the turn.
    final output = StreamController<String>(sync: true);
    final chat = OpenAIChatAccumulator();

    void release() {
      output.onCancel = null;
      _busy = false;
    }

    void fail(Object error, StackTrace stack) {
      if (!output.hasListener) return;
      release();
      output.addError(error, stack);
      output.close();
    }

    void finish() {
      if (!output.hasListener) return;
      try {
        _commit(message, _aggregate(chat.finish));
      } catch (error, stack) {
        fail(error, stack);
        return;
      }
      release();
      output.close();
    }

    output.onListen = () {
      // A stream can be listened to long after it was created.
      var acquired = false;
      try {
        _checkIdle();
        _busy = true;
        acquired = true;
        final source = _client.chatStream(_request(message)).map((chunk) {
          _aggregate(() => chat.add(chunk));
          return chunk;
        });
        final subscription = source.textDeltas().listen(
              output.add,
              onError: fail,
              onDone: finish,
              cancelOnError: true,
            );
        output
          ..onPause = subscription.pause
          ..onResume = subscription.resume
          ..onCancel = () {
            _busy = false;
            return subscription.cancel();
          };
      } catch (error, stack) {
        if (acquired) release();
        // A synchronous controller cannot emit during listen.
        scheduleMicrotask(() {
          output.addError(error, stack);
          output.close();
        });
      }
    };
    return output.stream;
  }

  // Only normalize failures from the accumulator, never upstream errors.
  T _aggregate<T>(T Function() action) {
    const invalid = MimoInvalidResponseException('Invalid chat stream.');
    try {
      return action();
    } on StateError {
      throw invalid;
    } on FormatException {
      throw invalid;
    }
  }
}
