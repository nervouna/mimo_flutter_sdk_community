# Local MiMo demo backend

Run this standalone package from a repository checkout with stable Dart 3.
It uses the SDK in the repository root. Flutter is optional for the separate UI.

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

The first stdout line is the base URL, normally `http://127.0.0.1:8787`.
The server binds only to IPv4 loopback. For a subprocess, run
`dart bin/server.dart --port=0` after dependency resolution, read one UTF-8
line from stdout and append paths such as `/health`. The line contains only
`http://127.0.0.1:<selected-port>` with no trailing slash. Ports 1–65535
select a specific port. Stop with Ctrl+C or SIGTERM on Unix and await exit.

**Offline is the default**, even with a key in the environment. Chat and
transcription identify their replies as demos. Speech plays a two-note chime.
The gateway keeps no conversation state. For the offline integration suite,
run `dart test -r expanded` here. All SDK HTTP traffic in live-mode tests
goes through mocks.

To opt into billable requests, supply a nonblank `MIMO_API_KEY` in the
server process environment and pass `--live`. Missing or blank keys fail
startup in that mode. The gateway uses the SDK's built-in endpoint, MiMo
V2.6 Flash for chat and the SDK's default ASR and TTS models. Text, images
and recordings leave the machine in live mode. Keep the key out of UI
builds, URLs, request bodies and client headers.

## Wire contract

Use the base URL printed at startup. Send relative paths without a query,
an absolute proxy URL or a fragment. The Host must be `127.0.0.1` or
`localhost` with the bound port. Native clients can omit Origin. For Flutter
web, serve the UI at exactly `http://127.0.0.1:7357` or
`http://localhost:7357`. CORS OPTIONS preflight returns 204 for the route's
method and permits only Content-Type as a requested header. Omit credentials.
The server rejects Authorization, Proxy-Authorization, api-key and x-api-key.
It does not copy caller headers into SDK requests.

Successful calls return HTTP 200. Use UTF-8 for JSON, with Content-Type
`application/json` or `application/json; charset=utf-8`. Send only the
fields shown below. No content encoding, multipart form, model overrides,
system prompts or remote media URLs are supported. All string limits count
UTF-16 code units (Dart `String.length`). Body limits count wire payload
bytes, including JSON and base64 overhead, even for chunked uploads.

### GET /health

Send no body. Read JSON `{"mode":"offline"}` or `{"mode":"live"}`.
Use this to label demo output, including audio. Health reports the selected
mode without contacting the provider.

### POST /chat

Send up to 2 MiB of JSON. A minimal request is
`{"messages":[{"role":"user","content":"Hello"}]}`.

```json
{
  "messages": [
    {"role":"user","content":"Hello"},
    {"role":"assistant","content":"Hi!"},
    {"role":"user","content":"Describe this image."}
  ],
  "image": {
    "mimeType":"image/png",
    "data":"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
  }
}
```

- Send 1–21 alternating messages, starting and ending with user. Retain at
  most ten completed user/assistant pairs plus the new user message. Each
  content string must be nonblank and at most 4,096 code units.
- Omit `image` for text only. One image may accompany the last user message.
  Send standard padded base64 without a data URL prefix. The gateway checks
  the signature for `image/png` or `image/jpeg` and limits decoded data to
  1 MiB (1,048,576 bytes). Earlier turns carry text only.

Read `application/x-ndjson; charset=utf-8` incrementally. Decode UTF-8
across network chunks, split on LF, then parse each line as JSON. Each
record is flushed separately. For example, the offline image reply is

```jsonl
{"delta":"Offline demo · "}
{"delta":"Received a PNG image. "}
{"delta":"This reply was generated locally."}
{"done":true}
```

Offline, the first fragment arrives immediately. The next two arrive about
500 ms apart, leaving roughly one second to try Stop before completion.

Append each delta verbatim, preserving spaces. Only `{"done":true}` marks a
complete assistant turn. Live replies require nonblank text and a normal
`stop` finish reason on choice zero. A bare upstream EOF or `[DONE]` without
that finish, empty output, filtering and length limits all produce an error.
A terminal `{"error":"Upstream request failed"}`
can occur before any delta or after partial text. Discard incomplete history
on error, cancellation or EOF without a terminal record. Close the HTTP
stream to cancel. The gateway cancels the SDK subscription on disconnect.
The SDK may still be waiting for upstream headers.

### POST /transcribe

Send **raw bytes** with Content-Type `audio/wav` or `audio/mpeg` (MP3).
The body must contain 1–5,242,880 bytes (5 MiB maximum). The sample trusts
the declared audio format. Read a JSON object with a string field `text`.
The offline response is `{"text":"Offline demo · Hello from the recording."}`.

### POST /speech

Send JSON such as `{"text":"Hello"}` within 8,192 bytes. Text must be
nonblank and at most 1,000 code units. Read the raw `audio/wav` response
as bytes. Offline audio is half a second of mono 16-bit PCM at 16 kHz.
The offline WAV can also serve as a deterministic upload for /transcribe.

### Errors

Check HTTP status before selecting the response decoder. Rejected requests
return `{"error":"Request rejected"}` with 400 for invalid input, 403 for
disallowed hosts, origins or credentials, 404 for unknown routes, 405 for
unsupported methods, 413 for limits or 415 for unsupported media.
An upstream failure before committing a response returns 502 with
`{"error":"Upstream request failed"}`. Once chat streaming begins, failures
use the terminal error line described above, even if SDK headers never arrive.

## Local use only

Other local programs can call this gateway. Host and Origin checks do not
authenticate users. Keep the listener on loopback and avoid port forwarding.
A production service needs TLS, authentication and authorization, quotas,
rate and concurrency limits, request deadlines, full media validation,
secret management, privacy controls and monitoring with redaction.
