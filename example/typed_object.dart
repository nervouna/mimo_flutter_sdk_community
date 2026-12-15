import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      final city = await capital(client);
      stdout.writeln(city.name);
    });

Future<City> capital(MimoClient client) => client.generateObject<City>(
      prompt: 'Give the capital of Japan in a string field named city.',
      fromJson: City.fromJson,
      maxCompletionTokens: 256,
    );

class City {
  const City(this.name);

  final String name;

  factory City.fromJson(Map<String, dynamic> json) {
    final name = json['city'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('Expected a city name.');
    }
    return City(name.trim());
  }
}
