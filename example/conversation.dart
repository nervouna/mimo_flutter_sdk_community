import 'dart:convert';
import 'dart:io';

import 'src/run.dart';

// Trusted backend only. Both turns may be billed, even if you cancel.
Future<void> main([List<String> args = const []]) => runExample((client) async {
      final chat = client.startChat(maxHistoryTurns: 2);
      final first = await chat.sendMessage('Name a planet with rings.');
      stdout.writeln('Committed: ${first.text}');

      // Simulate private storage in memory. Never log exported reasoning.
      final saved = jsonEncode(chat.exportHistory());
      final resumed = client.startChat(maxHistoryTurns: 2)
        ..restoreHistory(jsonDecode(saved));

      // Listen once. Treat the preview as disposable until normal completion.
      stdout.write('Preview: ');
      try {
        final reply = resumed.sendMessageStream('What are its rings made of?');
        await for (final part in reply) {
          stdout.write(part);
          if (args.contains('--cancel')) {
            // Returning from await-for cancels the subscription.
            stdout.writeln('\nCancelled. Discard the preview.');
            return;
          }
        }
      } catch (_) {
        // Includes finish_reason: length, even after visible text.
        stdout.writeln('\nIncomplete. Discard the preview.');
        rethrow;
      }
      stdout.writeln('\nCommitted: ${resumed.history.last.content}');
    });
