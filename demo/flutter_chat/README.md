# MiMo Chat for Chrome

This standalone Flutter example talks only to the [local Dart backend](../backend/README.md).
It stores up to ten completed exchanges in memory and sends their text with
each new prompt. Reloading or choosing **New conversation** clears the chat.

## Run locally

Use stable Dart and Flutter with web support. Start in the repository root
in two terminals. In the first, start the backend on its default port.

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

In the second, serve the app with Flutter’s bundled web resources.

```sh
cd demo/flutter_chat
flutter pub get
flutter run -d web-server --release --web-hostname=127.0.0.1 --web-port=7357 --no-web-resources-cdn
```

Open <http://127.0.0.1:7357> in Chrome. The client uses the fixed address
`http://127.0.0.1:8787`, ignores URL parameters and refuses redirects.
Keep both services on loopback. If **Disconnected** appears, check that
the backend is running and select the status badge to refresh `/health`.

**Offline demo** is the server default. It streams a sample reply, returns
a sample transcript and plays a two-note chime. For **Live** mode, set
`MIMO_API_KEY` only in the backend process environment and start it with
`dart run bin/server.dart --live`. Refresh the badge before continuing.
Messages, prior context, images and audio can leave your machine and incur
charges, including retries and speech requests. Never put keys in Flutter,
URLs or client headers. Start a new conversation before switching modes
to avoid sharing prior text.

## Try it

- Choose a starter to fill the composer. Edit it and press Enter or the up
  arrow to send. Shift+Enter inserts a line break. Use Tab to reach controls.
  Messages and replies are limited to 4,096 UTF-16 code units each.
- Attach one PNG or JPEG up to 1 MiB and add a prompt. Remove the preview
  with the close button. Only the current message includes image data.
- **Stop** interrupts a reply. **Retry** repeats the same prompt and image.
  Partial replies and their prompts stay out of subsequent context.
- **Record voice** requests microphone access. Stop to transcribe, or let
  recording finish automatically after 60 seconds. Audio is mono 16 kHz
  16-bit PCM WAV. Stopping sends it for transcription immediately. Review
  and edit the transcript before sending it as a message.
- If microphone access is denied, check Chrome’s site permissions and your
  system microphone settings. If recording is unsupported or unavailable,
  choose **Transcribe audio file** to upload a WAV or MP3 up to 5 MiB.
- Play a reply of up to 1,000 UTF-16 code units and use **Stop** to end
  playback. Check the site’s sound settings if playback is blocked.

## Offline checks

The integration test starts its own offline Dart backend on a free loopback
port. From this directory, resolve the backend dependencies first, then
return here to run the Flutter checks and build.

```sh
cd ../backend
dart pub get
cd ../flutter_chat
flutter pub get
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build web --release --no-web-resources-cdn
```

## Offline Simplified Chinese

Flutter’s bundled Roboto remains the primary font. The composer, including
transcribed text, and both sides of the conversation fall back to Noto Sans
SC Regular for Simplified Chinese. The font adds 8,331,336 bytes (7.95 MiB)
to the demo before compression. The published Dart SDK excludes the demo.

The [font](fonts/NotoSansSC-Regular.otf) and [SIL Open Font License 1.1](fonts/LICENSE)
are unmodified copies from [notofonts/noto-cjk, Sans2.004](https://github.com/notofonts/noto-cjk/tree/523d033d6cb47f4a80c58a35753646f5c3608a78),
at `Sans/SubsetOTF/SC/NotoSansSC-Regular.otf` and `LICENSE`. The web build
includes the license and [Adobe copyright notice](fonts/NOTICE.txt) alongside
the font. No font CDN is required.
