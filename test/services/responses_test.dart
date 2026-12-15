import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  final request = ResponsesRequest(model: 'm', input: '你好');
  const result = {
    'id': 'r',
    'status': 'completed',
    'output': [
      {'type': 'function_call', 'name': 'tool'},
      {
        'type': 'message',
        'content': [
          {'type': 'output_text', 'text': '你好'},
          {'type': 'refusal', 'text': 'ignore'},
          {'type': 'output_text', 'text': '!'},
        ]
      },
    ],
    'usage': {'total_tokens': 7}
  };

  MimoClient client(Stream<List<int>> bytes,
      {bool stream = true, int status = 200}) {
    final transport = MockClient.streaming((req, body) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/v1/responses');
      expect(jsonDecode(await body.bytesToString()),
          {...request.toJson(), 'stream': stream});
      return http.StreamedResponse(bytes, status);
    });
    final sdk = MimoClient(
        config: MimoClientConfig(
            apiKey: 'test',
            httpClient: transport,
            receiveTimeout: const Duration(milliseconds: 100)));
    addTearDown(sdk.dispose);
    return sdk;
  }

  test('serializes only set fields and validates input and token bounds', () {
    expect(request.toJson(), {'model': 'm', 'input': '你好'});
    const input = [
      {'role': 'user', 'content': 'hello'}
    ];
    const tools = [
      {'type': 'function', 'name': 'tool'}
    ];
    const text = {
      'format': {'type': 'json_object'}
    };
    expect(
        ResponsesRequest(
                model: 'm',
                input: input,
                instructions: 'help',
                maxOutputTokens: 131072,
                reasoningEffort: 'none',
                tools: tools,
                toolChoice: 'auto',
                text: text)
            .toJson(),
        {
          'model': 'm',
          'input': input,
          'instructions': 'help',
          'max_output_tokens': 131072,
          'reasoning': {'effort': 'none'},
          'tools': tools,
          'tool_choice': 'auto',
          'text': text
        });
    for (final invalid in [
      1,
      {},
      ['x']
    ]) {
      expect(() => ResponsesRequest(model: 'm', input: invalid),
          throwsArgumentError);
    }
    for (final invalid in [0, 131073]) {
      expect(
          () => ResponsesRequest(
              model: 'm', input: 'x', maxOutputTokens: invalid),
          throwsRangeError);
    }
    expect(
        ResponsesRequest(model: 'm', input: 'x', maxOutputTokens: 1)
            .maxOutputTokens,
        1);
  });

  test('returns mixed output, usage and joined text', () async {
    final sdk =
        client(Stream.value(utf8.encode(jsonEncode(result))), stream: false);
    final ResponsesResult value = await sdk.responses(request);
    expect(value.raw, result);
    expect(value.id, 'r');
    expect(value.status, 'completed');
    expect(value.output.first['name'], 'tool');
    expect(value.outputText, '你好!');
  });

  test(
      'decodes byte splits, SSE names, unknown events, nested response and DONE',
      () async {
    final data = 'event: response.output_text.delta\ndata: {"delta":"你"}\n\n'
        'data: {"type":"future","value":5}\n\n'
        'data: {"type":"response.completed","response":${jsonEncode(result)}}\n\n'
        'data: [DONE]\n\ndata: invalid\n\n';
    final sdk = client(Stream.fromIterable(utf8.encode(data).map((b) => [b])));
    final List<ResponsesEvent> events =
        await sdk.responsesStream(request).toList();
    expect(events, hasLength(3));
    expect(events.first.type, 'response.output_text.delta');
    expect(events.first.delta, '你');
    expect(events[1].type, 'future');
    expect(events[1].raw['value'], 5);
    expect(events[1].delta, isNull);
    expect(events.last.response?.outputText, '你好!');
  });

  test('maps bad payloads and provider failures to SDK errors', () async {
    for (final body in [
      'bad',
      '{}',
      '[]',
      '{"id":"r","status":"completed","output":[1]}'
    ]) {
      await expectLater(
          client(Stream.value(utf8.encode(body)), stream: false)
              .responses(request),
          throwsA(isA<MimoInvalidResponseException>()));
    }
    for (final body in [
      'bad',
      '{}',
      '{"type":"response.completed","response":1}'
    ]) {
      await expectLater(
          client(Stream.value(utf8.encode('data: $body\n\n')))
              .responsesStream(request),
          emitsError(isA<MimoInvalidResponseException>()));
    }
    await expectLater(
        client(Stream.value(utf8.encode('{"status":"failed"}')), stream: false)
            .responses(request),
        throwsA(isA<MimoApiException>()));
    for (final frame in [
      'data: {"type":"error"}',
      'data: {"type":"response.failed"}',
      'event: response.error\ndata: {}',
      'data: {"type":"response.completed","response":{"status":"failed"}}',
    ]) {
      await expectLater(
          client(Stream.value(utf8.encode('$frame\n\n')))
              .responsesStream(request),
          emitsError(isA<MimoApiException>()));
    }
    await expectLater(
        client(Stream.value([255, 10, 10])).responsesStream(request),
        emitsError(isA<MimoInvalidResponseException>()));
    await expectLater(
        client(Stream.value(utf8.encode('{}')), status: 401)
            .responsesStream(request),
        emitsError(isA<MimoAuthenticationException>()));
  });

  test('propagates cancellation and idle timeouts', () async {
    final cancelled = Completer<void>();
    final source = StreamController<List<int>>(onCancel: cancelled.complete);
    source.add(utf8.encode('data: {"type":"first"}\n\n'));
    await client(source.stream).responsesStream(request).first;
    await cancelled.future;
    await source.close();
    final idle = StreamController<List<int>>();
    await expectLater(client(idle.stream).responsesStream(request),
        emitsError(isA<MimoNetworkException>()));
    await idle.close();
  });
}
