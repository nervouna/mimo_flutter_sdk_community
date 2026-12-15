import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'browser_media.dart';
import 'chat.dart';

// BrowserClient defaults to same-origin credentials. The gateway is on
// a different port from both permitted UI origins.
void main() =>
    runApp(ChatApp(createClient: http.Client.new, media: BrowserMedia()));
