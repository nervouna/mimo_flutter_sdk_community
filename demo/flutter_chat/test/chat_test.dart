import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mimo_chat/chat.dart';
import 'package:mimo_chat/media.dart';

final wav = encodeWav(Float32List(100));
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
  '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class FakeMedia implements Media {
  bool recording = false;
  bool denied = false;
  bool disposed = false;
  Completer<void>? playing;

  @override
  Future<MediaFile?> pick({required bool image}) async => image
      ? MediaFile('image/png', png)
      : MediaFile('audio/mpeg', Uint8List.fromList([1, 2]));

  @override
  Future<void> startRecording() async {
    if (denied) throw StateError('private');
    recording = true;
  }

  @override
  MediaFile stopRecording() {
    recording = false;
    return MediaFile('audio/wav', wav);
  }

  @override
  Future<void> play(Uint8List audio) {
    expect(audio, wav);
    playing = Completer<void>();
    return playing!.future;
  }

  @override
  void stopPlaying() {
    playing?.complete();
    playing = null;
  }

  @override
  void dispose() {
    disposed = true;
    recording = false;
    stopPlaying();
  }
}

class Server extends http.BaseClient {
  String mode = 'offline';
  final chats = <Map<String, dynamic>>[];
  final streams = <StreamController<List<int>>>[];
  final uploads = <http.Request>[];
  int aborted = 0;
  Completer<void>? headers;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest input) async {
    final r = input as http.AbortableRequest;
    http.StreamedResponse reply(List<int> bytes, String type) =>
        http.StreamedResponse(
          Stream.value(bytes),
          200,
          headers: {'content-type': type},
        );
    switch (r.url.path) {
      case '/health':
        return reply(
          utf8.encode(jsonEncode({'mode': mode})),
          'application/json',
        );
      case '/transcribe':
        uploads.add(r);
        return reply(utf8.encode('{"text":"Hello"}'), 'application/json');
      case '/speech':
        expect(jsonDecode(utf8.decode(r.bodyBytes)), {'text': 'Answer'});
        return reply(wav, 'audio/wav');
      case '/chat':
        chats.add(jsonDecode(utf8.decode(r.bodyBytes)));
        final bytes = StreamController<List<int>>();
        streams.add(bytes);
        r.abortTrigger!.then((_) {
          if (!bytes.isClosed) aborted++;
        });
        if (headers case final pending?) await pending.future;
        return http.StreamedResponse(
          bytes.stream,
          200,
          headers: {'content-type': 'application/x-ndjson'},
        );
      default:
        throw StateError('Unexpected route');
    }
  }

  void delta(String text) =>
      streams.last.add(utf8.encode('${jsonEncode({'delta': text})}\n'));

  void finish({bool fail = false}) {
    streams.last.add(
      utf8.encode(fail ? '{"error":"private"}\n' : '{"done":true}\n'),
    );
    unawaited(streams.last.close());
  }
}

void main() {
  late Server server;
  late FakeMedia media;
  final field = find.byType(TextField);

  Future<void> launch(WidgetTester t, {String mode = 'offline'}) async {
    server = Server()..mode = mode;
    media = FakeMedia();
    await t.pumpWidget(ChatApp(createClient: () => server, media: media));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.byTooltip(label));
    await t.pump();
    await t.pump();
  }

  Future<void> send(WidgetTester t, String text) async {
    await t.enterText(field, text);
    await t.pump();
    await tap(t, 'Send message');
  }

  testWidgets('composer and both chat roles use the Chinese fallback', (
    t,
  ) async {
    await launch(t);
    const prompt = '你好，MiMo！请介绍一下 Dart。';
    const reply = '当然可以。';
    await send(t, prompt);
    server.delta(reply);
    server.finish();
    await t.pumpAndSettle();

    final styles = [
      t.widget<EditableText>(find.byType(EditableText)).style,
      for (final message in [prompt, reply])
        t
            .widget<RichText>(
              find.descendant(
                of: find.text(message),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style!,
    ];
    for (final style in styles) {
      expect(style.fontFamily, isNot('Noto Sans SC'));
      expect(style.fontFamilyFallback, contains('Noto Sans SC'));
    }
  });

  testWidgets('starter prompts focus a multiline draft without sending', (
    t,
  ) async {
    await launch(t);
    await t.tap(find.text('Learn Dart'));
    await t.pumpAndSettle();
    final input = t.widget<TextField>(field);
    expect(input.focusNode!.hasFocus, isTrue);
    expect(input.controller!.text, contains('Dart streams'));
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(input.controller!.text, endsWith('\n'));
    expect(server.chats, isEmpty);
  });

  testWidgets('recording automatically stops and transcribes at one minute', (
    t,
  ) async {
    await launch(t);
    await tap(t, 'Record voice');
    await t.pump(const Duration(seconds: 60));
    await t.pumpAndSettle();
    expect(media.recording, isFalse);
    expect(server.uploads.single.bodyBytes, wav);
  });

  testWidgets(
    'health, keyboard send, incremental text, retry, history and clear',
    (t) async {
      await launch(t);
      expect(find.text('Offline demo'), findsOneWidget);
      await t.enterText(field, 'First');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      await t.pump();
      server.delta('part');
      await t.pump();
      await t.pump();
      expect(find.text('part'), findsOneWidget);
      server.finish(fail: true);
      await t.pumpAndSettle();
      expect(find.textContaining('private'), findsNothing);
      await t.tap(find.text('Retry'));
      await t.pump();
      expect(server.chats.last, server.chats.first);
      server.delta('Answer');
      server.finish();
      await t.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      await send(t, 'Next');
      expect(server.chats.last['messages'], [
        {'role': 'user', 'content': 'First'},
        {'role': 'assistant', 'content': 'Answer'},
        {'role': 'user', 'content': 'Next'},
      ]);
      await tap(t, 'New conversation');
      expect(find.text('First'), findsNothing);
      expect(server.aborted, 1);
      unawaited(server.streams.last.close());
    },
  );

  testWidgets('stop aborts an idle stream and ignores late completion', (
    t,
  ) async {
    await launch(t);
    await send(t, 'Old');
    final old = server.streams.last;
    server.delta('partial');
    await t.pump();
    await tap(t, 'Stop generation');
    expect(server.aborted, 1);
    expect(old.hasListener, isFalse);
    await send(t, 'New');
    old.add(utf8.encode('{"delta":"late"}\n{"done":true}\n'));
    unawaited(old.close());
    expect(server.chats.last['messages'], [
      {'role': 'user', 'content': 'New'},
    ]);
    server.delta('Fresh');
    server.finish();
    await t.pumpAndSettle();
    expect(find.text('Fresh'), findsOneWidget);
    expect(find.textContaining('late'), findsNothing);
  });

  testWidgets(
    'explicit recording, editable transcript, file fallback and playback',
    (t) async {
      await launch(t, mode: 'live');
      expect(find.textContaining('Live'), findsWidgets);
      expect(media.recording, isFalse);
      await tap(t, 'Record voice');
      expect(media.recording, isTrue);
      await tap(t, 'Stop recording');
      await t.pumpAndSettle();
      expect(media.recording, isFalse);
      expect(server.uploads.single.bodyBytes, wav);
      expect(
        server.uploads.single.headers['content-type'],
        startsWith('audio/wav'),
      );
      expect(t.widget<TextField>(field).controller!.text, 'Hello');
      await send(t, 'Edited');
      server.delta('Answer');
      server.finish();
      await t.pumpAndSettle();
      await tap(t, 'Play reply');
      expect(media.playing, isNotNull);
      await tap(t, 'Stop playback');
      expect(media.playing, isNull);
      await tap(t, 'Transcribe audio file');
      await t.pumpAndSettle();
      expect(
        server.uploads.last.headers['content-type'],
        startsWith('audio/mpeg'),
      );
      await tap(t, 'Record voice');
      await t.pumpWidget(const SizedBox());
      expect(media.disposed, isTrue);
      expect(media.recording, isFalse);
    },
  );

  testWidgets('permission failure is safe and offers a fallback', (t) async {
    await launch(t);
    media.denied = true;
    await tap(t, 'Record voice');
    expect(find.textContaining('microphone permission'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
    expect(server.uploads, isEmpty);
  });

  testWidgets('360px image preview, removal, wire payload and long replies', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await launch(t);
    await tap(t, 'Attach image');
    expect(find.byType(Image), findsOneWidget);
    await tap(t, 'Remove image');
    expect(find.byType(Image), findsNothing);
    await tap(t, 'Attach image');
    await send(t, 'x' * 500);
    expect(server.chats.single['image'], {
      'mimeType': 'image/png',
      'data': base64Encode(png),
    });
    server.delta('y' * 1200);
    server.finish();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await send(t, 'More');
    expect(server.chats.last.containsKey('image'), isFalse);
    await tap(t, 'Stop generation');
    unawaited(server.streams.last.close());
  });

  testWidgets('unknown health disables sending until reconnect', (t) async {
    await launch(t, mode: 'unknown');
    expect(find.text('Disconnected'), findsOneWidget);
    await t.enterText(field, 'Draft');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(server.chats, isEmpty);
    server.mode = 'offline';
    await tap(t, 'Refresh connection');
    expect(find.text('Offline demo'), findsOneWidget);
  });

  testWidgets('late headers after Stop cannot finish the next request', (
    t,
  ) async {
    await launch(t);
    final pending = server.headers = Completer<void>();
    await send(t, 'Old');
    await tap(t, 'Stop generation');
    expect(server.aborted, 1);
    server.headers = null;
    await send(t, 'New');
    pending.complete();
    await t.pump();
    expect(server.streams.first.hasListener, isFalse);
    unawaited(server.streams.first.close());
    server.delta('Answer');
    server.finish();
    await t.pumpAndSettle();
    expect(find.text('Answer'), findsOneWidget);
    expect(find.text('Old'), findsNothing);
  });

  testWidgets('a change to live mode requires a fresh user action', (t) async {
    await launch(t);
    server.mode = 'live';
    await send(t, 'Draft');
    expect(find.text('Live · Billable'), findsOneWidget);
    expect(server.chats, isEmpty);
    expect(find.text('Retry'), findsOneWidget);
  });
}
