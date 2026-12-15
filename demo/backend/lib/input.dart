import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

const mib = 1024 * 1024;

class BadRequest implements Exception {
  final int status;
  const BadRequest([this.status = 400]);
}

Future<Uint8List> readBody(HttpRequest request, int limit) async {
  if (request.contentLength > limit) throw const BadRequest(413);
  final bytes = BytesBuilder(copy: false);
  await for (final part in request) {
    if (part.length > limit - bytes.length) throw const BadRequest(413);
    bytes.add(part);
  }
  if (bytes.isEmpty) throw const BadRequest();
  return bytes.takeBytes();
}

Future<Map<String, dynamic>> readJson(HttpRequest request, int limit) async {
  final bytes = await readBody(request, limit);
  try {
    final body = jsonDecode(utf8.decode(bytes));
    if (body is Map<String, dynamic>) return body;
  } on FormatException {
    throw const BadRequest();
  }
  throw const BadRequest();
}

String textField(Object? value, int limit) {
  if (value is! String || value.trim().isEmpty) throw const BadRequest();
  if (value.length > limit) throw const BadRequest(413);
  return value;
}

OpenAIImageBase64Content _image(Object? image) {
  if (image case {'mimeType': String mime, 'data': String data}
      when image.length == 2) {
    final signature = switch (mime) {
      'image/png' => const [137, 80, 78, 71, 13, 10, 26, 10],
      'image/jpeg' => const [255, 216, 255],
      _ => throw const BadRequest(),
    };
    if (data.length > (mib + 2) ~/ 3 * 4) throw const BadRequest(413);
    final Uint8List bytes;
    try {
      bytes = base64Decode(data);
    } on FormatException {
      throw const BadRequest();
    }
    if (bytes.length > mib) throw const BadRequest(413);
    if (base64Encode(bytes) != data || bytes.length <= signature.length) {
      throw const BadRequest();
    }
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) throw const BadRequest();
    }
    return OpenAIImageBase64Content(data, mime);
  }
  throw const BadRequest();
}

List<OpenAIMessage> chatMessages(Map<String, dynamic> body) {
  final history = body['messages'];
  if (body.keys.any((key) => key != 'messages' && key != 'image') ||
      history is! List ||
      history.length.isEven) {
    throw const BadRequest();
  }
  if (history.length > 21) throw const BadRequest(413);
  final messages = <OpenAIMessage>[];
  for (var i = 0; i < history.length; i++) {
    final item = history[i];
    if (item is! Map ||
        item.length != 2 ||
        item['role'] != (i.isEven ? 'user' : 'assistant')) {
      throw const BadRequest();
    }
    final text = textField(item['content'], 4096);
    if (i == history.length - 1 && body.containsKey('image')) {
      messages.add(OpenAIMessage.userContent([
        OpenAIMessageContent.text(text),
        _image(body['image']),
      ]));
    } else {
      messages.add(
          i.isEven ? OpenAIMessage.user(text) : OpenAIMessage.assistant(text));
    }
  }
  return messages;
}
