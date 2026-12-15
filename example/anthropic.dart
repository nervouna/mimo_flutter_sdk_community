import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';
import 'src/weather.dart';

Future<void> main([List<String> args = const []]) => runExample((client) async {
      final thinking = args.contains('--thinking');
      final tools = args.contains('--tools');
      final request = AnthropicMessagesRequest(
        model: MimoModel.mimoV26Pro.id,
        maxTokens: thinking ? 2048 : 256,
        system: 'Answer briefly.',
        messages: [
          AnthropicMessage.user(
              tools ? 'Weather in Beijing?' : 'What is 25 × 47?'),
        ],
        thinking: thinking
            ? const AnthropicThinkingConfig.enabled(budgetTokens: 1024)
            : null,
        tools: tools
            ? const [
                AnthropicTool(
                  name: 'get_weather',
                  description: 'Look up the weather in a city.',
                  inputSchema: weatherSchema,
                ),
              ]
            : null,
        toolChoice: tools ? const AnthropicToolChoice.auto() : null,
      );

      if (args.contains('--stream')) {
        await for (final event in client.messagesStream(request)) {
          if (event is AnthropicContentBlockDeltaEvent) {
            final delta = event.delta;
            if (delta is AnthropicTextDelta) stdout.write(delta.text);
          }
        }
        stdout.writeln();
        return;
      }

      final response = await client.messages(request);
      for (final block in response.content) {
        if (block is AnthropicTextContent) stdout.writeln(block.text);
        if (block is AnthropicToolUseContent) {
          stdout.writeln('Tool requested. No external tool was run.');
        }
      }
      stdout.writeln('Output tokens: ${response.usage?.outputTokens}');
    });
