import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  if (args.length > 1) {
    stderr.writeln('Usage: dart tool/check_consumer.dart [sdk-directory]');
    exitCode = 64;
    return;
  }

  var stage = 'temporary package setup';
  try {
    final sdk = args.isEmpty ? Directory.current : Directory(args.single);
    final temp = await Directory.systemTemp.createTemp('mimo_consumer_');
    try {
      await File.fromUri(temp.uri.resolve('pubspec.yaml')).writeAsString('''
name: mimo_consumer
environment:
  sdk: ">=3.0.0 <4.0.0"
dependencies:
  mimo_flutter_sdk_community:
    path: ${jsonEncode(sdk.absolute.path)}
  http: ">=1.0.0 <2.0.0"
''');
      await File.fromUri(temp.uri.resolve('consumer.dart'))
          .writeAsString(_consumer);
      await File.fromUri(temp.uri.resolve('web.dart')).writeAsString(_web);

      Future<void> dart(String step, List<String> arguments) async {
        stage = step;
        final result = await Process.run(
          Platform.resolvedExecutable,
          arguments,
          workingDirectory: temp.path,
          includeParentEnvironment: false,
          environment: {
            for (final key in [
              'HOME', 'USERPROFILE', 'LOCALAPPDATA', 'PATH', 'SYSTEMROOT',
              'TMPDIR', 'TEMP', 'PUB_CACHE', 'PUB_HOSTED_URL',
            ])
              if (Platform.environment.containsKey(key))
                key: Platform.environment[key]!,
            'DART_SUPPRESS_ANALYTICS': 'true',
          },
        );
        // Compiler and pub diagnostics can contain paths and source excerpts.
        if (result.exitCode != 0) throw StateError(step);
      }

      await dart('offline resolution', ['pub', 'get', '--offline']);
      await dart('offline fixtures', ['consumer.dart']);
      await dart(
          'web compilation', ['compile', 'js', 'web.dart', '-o', 'web.js']);
    } finally {
      try {
        await temp.delete(recursive: true);
      } on FileSystemException {
        stage = 'temporary package cleanup';
        rethrow;
      }
    }
    stdout.writeln('Offline consumer and web compilation passed.');
  } catch (_) {
    stderr.writeln('Consumer check failed during $stage.');
    exitCode = 1;
  }
}

const _web = r'''
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

void main() {
  MimoClient.withApiKey('offline').dispose();
}
''';

const _consumer = r'''
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

void check(bool ok) {
  if (!ok) throw StateError('Unexpected consumer result');
}

http.Response reply(Object json) => http.Response(jsonEncode(json), 200);

http.Response chat(Map<String, dynamic> message) => reply({
  'id': 'c', 'object': 'chat.completion', 'created': 0, 'model': 'm',
  'choices': [
    {
      'index': 0,
      'message': {'role': 'assistant', ...message},
      'finish_reason': message.containsKey('tool_calls') ? 'tool_calls' : 'stop',
    },
  ],
});

Future<http.Response> fixture(http.Request request) async {
  check(request.method == 'POST' && request.url.host == 'offline.invalid');
  final body = jsonDecode(utf8.decode(request.bodyBytes));
  switch (request.url.path) {
    case '/v1/responses':
      check(body['model'] == 'custom/responses' && body['input'] == 'Hi');
      if (body['stream'] == true) {
        return http.Response('data: {"type":"response.output_text.delta",'
            '"delta":"part"}\n\ndata: [DONE]\n\n', 200);
      }
      return reply({
        'id': 'r', 'status': 'completed',
        'output': [
          {
            'type': 'message',
            'content': [{'type': 'output_text', 'text': 'response'}],
          },
        ],
      });
    case '/anthropic/v1/messages':
      check(body['model'] == 'custom/messages' && body['max_tokens'] == 8);
      if (body['stream'] == true) {
        return http.Response('data: {"type":"message_stop"}\n\n', 200);
      }
      return reply({
        'id': 'a', 'type': 'message', 'role': 'assistant', 'model': 'm',
        'content': [{'type': 'text', 'text': 'message'}],
      });
    case '/v1/chat/completions':
      final messages = body['messages'] as List;
      if (body['audio'] != null) {
        check(body['audio']['format'] == 'wav');
        return chat({'audio': {'data': 'AQID'}});
      }
      if (body['model'] == MimoModel.mimoV25Asr.id) {
        check(messages.single['content'][0]['input_audio']['data'] ==
            'data:audio/wav;base64,AQID');
        return chat({'content': 'heard'});
      }
      if (body['stream'] == true) {
        if (body['model'] == 'custom/session') {
          check(messages.length == 3 && messages[1]['content'] == 'answer');
        }
        return http.Response('data: {"id":"c","object":"chat.completion.chunk",'
            '"created":0,"model":"m","choices":[{"index":0,'
            '"delta":{"content":"part"},"finish_reason":"stop"}]}\n\n'
            'data: [DONE]\n\n', 200);
      }
      check(body['stream'] == false);
      if (body['response_format']?['type'] == 'json_object') {
        return chat({'content': '{"count":7}'});
      }
      if (body['tools'] != null) {
        check(body['tools'][0]['function']['name'] == 'double_it');
        if (messages.last['role'] == 'tool') {
          check(messages.last['tool_call_id'] == 'call');
          check(messages.last['content'] == '8');
          return chat({'content': 'done'});
        }
        return chat({
          'tool_calls': [
            {
              'id': 'call', 'type': 'function',
              'function': {'name': 'double_it', 'arguments': '{"n":4}'},
            },
          ],
        });
      }
      return chat({'content': 'answer'});
    default:
      throw StateError('Unexpected route');
  }
}

class Transport extends http.BaseClient {
  final mock = MockClient(fixture);
  int closes = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      mock.send(request);

  @override
  void close() {
    closes++;
    mock.close();
  }
}

Future<void> main() async {
  final transport = Transport();
  final client = MimoClient(
    config: const MimoClientConfig(
      apiKey: 'offline', baseUrl: 'https://offline.invalid',
    ),
    httpClient: transport,
  );
  try {
    final request = OpenAIChatRequest(
      model: 'custom/chat', messages: [OpenAIMessage.user('Hi')],
    );
    check((await client.chat(request)).text == 'answer');
    check((await client.chatStream(request).collect()).text == 'part');
    check(await client.generateText('Hi') == 'answer');
    check(await client.streamText('Hi').join() == 'part');

    final ChatSession session = client.startChat(model: 'custom/session');
    check((await session.sendMessage('A')).text == 'answer');
    check(await session.sendMessageStream('B').join() == 'part');
    check(session.history.map((m) => m.content).join(',') == 'A,answer,B,part');

    final count = await client.generateObject<int>(
      prompt: 'Count', fromJson: (json) => JsonExtractor.integer(json, 'count'),
    );
    check(count == 7);
    final tool = MimoTool(
      name: 'double_it',
      parameters: const {'type': 'object'},
      execute: (args) => (args['n'] as int) * 2,
    );
    check(await client.generateText('Double', tools: [tool]) == 'done');

    final responses = ResponsesRequest(model: 'custom/responses', input: 'Hi');
    check((await client.responses(responses)).outputText == 'response');
    check((await client.responsesStream(responses).single).delta == 'part');

    final messages = AnthropicMessagesRequest(
      model: 'custom/messages', maxTokens: 8,
      messages: [AnthropicMessage.user('Hi')],
    );
    final result = await client.messages(messages);
    check((result.content.single as AnthropicTextContent).text == 'message');
    final event = await client.messagesStream(messages).single;
    check(event is AnthropicMessageStopEvent);

    final bytes = await client.tts(input: 'Hi', format: TtsAudioFormat.wav);
    check(base64Encode(bytes) == 'AQID');
    final text = await client.transcribe(audio: bytes, format: AsrAudioFormat.wav);
    check(text == 'heard');
  } finally {
    client.dispose();
  }
  client.dispose();
  check(transport.closes == 1);
  try {
    await client.generateText('closed');
    throw StateError('Disposed client accepted a request');
  } on MimoNetworkException {
    // Disposed clients reject new requests.
  }
}
''';
