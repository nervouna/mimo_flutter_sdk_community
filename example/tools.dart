import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';
import 'src/weather.dart';

Future<void> main([List<String> args = const []]) => runExample((client) async {
      final request = OpenAIChatRequest(
        model: MimoModel.mimoV26Pro.id,
        messages: [OpenAIMessage.user('What is the weather in Beijing?')],
        tools: [
          OpenAITool.function(
            name: 'get_weather',
            description: 'Look up the weather in a city.',
            parameters: weatherSchema,
          ),
        ],
        toolChoice: const OpenAIToolChoice.auto(),
        maxCompletionTokens: 256,
      );

      if (args.contains('--stream')) {
        final calls = OpenAIToolCallAccumulator();
        await for (final chunk in client.chatStream(request)) {
          for (final choice in chunk.choices) {
            if (choice.index != 0) continue;
            choice.delta.toolCallDeltas?.forEach(calls.add);
            stdout.write(choice.delta.content ?? '');
          }
        }
        stdout.writeln();
        calls.finish().forEach(inspectCall);
      } else {
        final response = await client.chat(request);
        for (final choice in response.choices) {
          choice.message.toolCalls?.forEach(inspectCall);
        }
        if (response.text != null) stdout.writeln(response.text);
      }
    });

void inspectCall(OpenAIToolCall call) {
  final arguments = call.function.parseArguments();
  if (call.function.name == 'get_weather' && arguments['city'] is String) {
    stdout.writeln('Weather requested. No external tool was run.');
  }
}
