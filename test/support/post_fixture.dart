import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

/// Adapt existing JSON POST assertions to the streaming send API.
/// Tests that stub send directly override this fallback.
void forwardSendToPostFixture(http.Client client) {
  when(() => client.send(any())).thenAnswer((call) async {
    final request = call.positionalArguments.single as http.Request;
    expect(request.method, 'POST');
    final response = await client.post(
      request.url,
      headers: request.headers,
      body: utf8.decode(request.bodyBytes),
    );
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  });
}
