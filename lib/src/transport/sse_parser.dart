import 'dart:async';
import 'dart:convert';

import 'anthropic_sse_data.dart';
import 'sse_event.dart';

/// Parses a byte stream into [SseEvent] objects.
///
/// Handles the SSE protocol:
/// - Ignores lines starting with `:` (comments)
/// - Accumulates `event:` and `data:` lines
/// - Emits on blank line separator
/// - Supports multi-line data (multiple `data:` lines joined by `\n`)
class SseParser {
  /// Parses a byte stream into a stream of raw SSE events.
  static Stream<SseEvent> parse(Stream<List<int>> byteStream) {
    var eventType = '';
    final data = StringBuffer();
    return byteStream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .transform(StreamTransformer<String, SseEvent>.fromHandlers(
      handleData: (line, sink) {
        if (line.isEmpty) {
          if (data.isNotEmpty) {
            sink.add(SseEvent(eventType: eventType, data: data.toString()));
            data.clear();
          }
          eventType = '';
        } else if (line.startsWith('data:')) {
          final value = line.substring(5);
          if (data.isNotEmpty) data.write('\n');
          data.write(value.startsWith(' ') ? value.substring(1) : value);
        } else if (line.startsWith('event:')) {
          eventType = line.substring(6).trimLeft();
        }
      },
    ));
  }
}

/// Typed SSE parser for OpenAI API format.
///
/// Filters out the `[DONE]` sentinel and decodes JSON data.
class OpenAISseParser {
  /// Returns a stream of parsed JSON maps from the OpenAI SSE stream.
  static Stream<Map<String, dynamic>> parse(Stream<List<int>> byteStream) {
    return SseParser.parse(byteStream)
        .takeWhile((event) => !event.isDone)
        .map((event) => jsonDecode(event.data) as Map<String, dynamic>);
  }
}

/// Typed SSE parser for Anthropic API format.
///
/// Returns event type alongside decoded JSON data.
class AnthropicSseParser {
  /// Returns a stream of [AnthropicSseData] from the Anthropic SSE stream.
  static Stream<AnthropicSseData> parse(
    Stream<List<int>> byteStream,
  ) {
    return SseParser.parse(byteStream)
        .takeWhile((event) => !event.isDone)
        .where((event) => event.data.isNotEmpty)
        .map((event) {
      final decoded = jsonDecode(event.data) as Map<String, dynamic>;
      return AnthropicSseData(eventType: event.eventType, json: decoded);
    });
  }
}
