import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

/// Loads and decodes one photo. Throws when it fails or when [abort] completes.
/// Calls `alive` while the bytes are coming.
typedef PhotoFetch =
    Future<ui.Image> Function(Uri uri, {
      Map<String, String>? headers,
      Uint8List? body,
      required Future<void> abort,
      required void Function() alive,
    });

final _client = http.Client();

/// Photos that are decoded at the same time.
const _maxDecodes = 3;
int _decodes = 0;
final Queue<Completer<void>> _waiting = Queue();

/// The engine decodes outside of the UI thread on iOS and Android. In browsers
/// it may not, there this is only a fallback.
Future<ui.Image> fetchPhoto(
  Uri uri, {
  Map<String, String>? headers,
  Uint8List? body,
  required Future<void> abort,
  required void Function() alive,
}) async {
  final request = http.AbortableRequest(body == null ? 'GET' : 'POST', uri, abortTrigger: abort);
  if (headers != null) request.headers.addAll(headers);
  if (body != null) request.bodyBytes = body;

  final response = await _client.send(request);
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    alive();
    bytes.add(chunk);
  }
  if (response.statusCode != 200) throw http.ClientException('status ${response.statusCode}', uri);
  return _decode(bytes.takeBytes());
}

Future<ui.Image> _decode(Uint8List bytes) async {
  if (_decodes < _maxDecodes) {
    _decodes++;
  } else {
    final turn = Completer<void>();
    _waiting.add(turn);
    await turn.future;
  }
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } finally {
    if (_waiting.isEmpty) {
      _decodes--;
    } else {
      _waiting.removeFirst().complete();
    }
  }
}
