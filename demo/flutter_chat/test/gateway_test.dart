import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mimo_chat/gateway.dart';
import 'package:mimo_chat/media.dart';

class Transport extends http.BaseClient {
  final headers = Completer<http.StreamedResponse>();
  final request = Completer<http.AbortableRequest>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest input) {
    final req = input as http.AbortableRequest;
    request.complete(req);
    req.abortTrigger!.then((_) {
      if (!headers.isCompleted)
        headers.completeError(http.RequestAbortedException());
    });
    return headers.future;
  }

  void reply(Stream<List<int>> bytes, {int status = 200}) {
    headers.complete(
      http.StreamedResponse(
        bytes,
        status,
        headers: {'content-type': 'application/x-ndjson; charset=utf-8'},
      ),
    );
  }
}

void main() {
  late Transport transport;
  late Gateway gateway;

  setUp(() {
    transport = Transport();
    gateway = Gateway(transport);
    addTearDown(gateway.close);
  });

  test(
    'only loopback, no redirects, bounded alternating text history and one image',
    () async {
      final history = List.generate(12, (i) => Turn('u$i', 'a$i'));
      final image = MediaFile(
        'image/jpeg',
        Uint8List.fromList([255, 216, 255, 1]),
      );
      transport.reply(
        Stream.value(utf8.encode('{"delta":"ok"}\n{"done":true}\n')),
      );
      expect(await gateway.chat(history, 'now', image).toList(), ['ok']);
      final request = await transport.request.future;
      expect(request.url.toString(), 'http://127.0.0.1:8787/chat');
      expect(request.followRedirects, isFalse);
      expect(request.method, 'POST');
      expect(jsonDecode(utf8.decode(request.bodyBytes)), {
        'messages': [
          for (var i = 2; i < 12; ++i) ...[
            {'role': 'user', 'content': 'u$i'},
            {'role': 'assistant', 'content': 'a$i'},
          ],
          {'role': 'user', 'content': 'now'},
        ],
        'image': {'mimeType': 'image/jpeg', 'data': base64Encode(image.bytes)},
      });
    },
  );

  test(
    'publishes each delta before EOF across UTF-8 and line boundaries',
    () async {
      final bytes = StreamController<List<int>>();
      transport.reply(bytes.stream);
      final chunks = StreamIterator(gateway.chat([], 'hi', null));
      final first = chunks.moveNext();
      for (final b in utf8.encode('{"delta":" 你好 "}\n')) {
        bytes.add([b]);
      }
      expect(await first, isTrue);
      expect(chunks.current, ' 你好 ');
      bytes.add(utf8.encode('{"delta":"!"}\n{"done":true}\n'));
      unawaited(bytes.close());
      expect(await chunks.moveNext(), isTrue);
      expect(chunks.current, '!');
      expect(await chunks.moveNext(), isFalse);
    },
  );

  for (final tail in [
    '',
    '{"error":"private"}',
    '{"done":false}',
    '{"done":true,"error":"x"}',
    'bad',
  ]) {
    test('rejects an incomplete response ending in "$tail"', () async {
      transport.reply(Stream.value(utf8.encode('{"delta":"part"}\n$tail')));
      await expectLater(
        gateway.chat([], 'hi', null),
        emitsInOrder(['part', emitsError(anything)]),
      );
    });
  }

  test('HTTP failure and blank completion cannot become turns', () async {
    transport.reply(
      Stream.value(utf8.encode('{"delta":"ok"}\n{"done":true}\n')),
      status: 502,
    );
    await expectLater(gateway.chat([], 'hi', null).toList(), throwsA(anything));
    final other = Transport()
      ..reply(Stream.value(utf8.encode('{"done":true}\n')));
    final blank = Gateway(other);
    addTearDown(blank.close);
    await expectLater(blank.chat([], 'hi', null).toList(), throwsA(anything));
  });

  test('stop signals the HTTP transport while waiting for headers', () async {
    final failed = expectLater(
      gateway.chat([], 'hi', null).toList(),
      throwsA(isA<http.RequestAbortedException>()),
    );
    final request = await transport.request.future;
    gateway.close();
    await request.abortTrigger;
    await failed;
  });

  test('invalid images and oversized uploads are refused locally', () {
    expect(() => MediaFile('image/png', Uint8List(10)), throwsFormatException);
    expect(
      () => MediaFile('audio/mpeg', Uint8List(5242881)),
      throwsFormatException,
    );
    expect(() => MediaFile('audio/wav', Uint8List(0)), throwsFormatException);
  });

  test('recording is 16 kHz mono signed PCM with correct WAV sizes', () {
    final data = ByteData.sublistView(
      encodeWav(Float32List.fromList([-1, 0, 1])),
    );
    final bytes = data.buffer.asUint8List();
    expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
    expect(String.fromCharCodes(bytes.sublist(8, 16)), 'WAVEfmt ');
    expect(data.getUint32(4, Endian.little), bytes.length - 8);
    expect(data.getUint16(20, Endian.little), 1);
    expect(data.getUint16(22, Endian.little), 1);
    expect(data.getUint32(24, Endian.little), 16000);
    expect(data.getUint16(34, Endian.little), 16);
    expect(String.fromCharCodes(bytes.sublist(36, 40)), 'data');
    expect(data.getUint32(40, Endian.little), 6);
    expect(data.getInt16(44, Endian.little), -32768);
    expect(data.getInt16(48, Endian.little), 32767);
  });
}
