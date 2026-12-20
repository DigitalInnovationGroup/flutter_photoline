import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;

import 'package:photoline/src/loader/fetch.dart' as main_thread;
import 'package:web/web.dart' as web;

/// Safari decodes a photo on the thread that asks for it, so the photo is
/// loaded and decoded in a worker. The page gets a ready bitmap.
const _source = '''
const jobs = new Map();
let tail = Promise.resolve();
onmessage = async ({data: {id, uri, headers, body}}) => {
  if (!uri) return jobs.get(id)?.abort();
  const job = new AbortController();
  jobs.set(id, job);
  try {
    const response = await fetch(uri, {method: body ? 'POST' : 'GET', headers, body, signal: job.signal});
    if (response.status !== 200) throw new Error('status ' + response.status);
    const reader = response.body.getReader();
    const parts = [];
    let told = 0;
    for (;;) {
      const {done, value} = await reader.read();
      if (done) break;
      parts.push(value);
      if (Date.now() - told > 1000) {
        told = Date.now();
        postMessage({id, alive: true});
      }
    }
    const blob = new Blob(parts, {type: response.headers.get('content-type') || ''});
    const decoded = tail.then(() => {
      if (job.signal.aborted) throw new Error('aborted');
      return createImageBitmap(blob);
    });
    tail = decoded.catch(() => {});
    const image = await decoded;
    postMessage({id, image}, [image]);
  } catch (e) {
    postMessage({id, error: String(e)});
  } finally {
    jobs.delete(id);
  }
};
''';

extension type _Answer._(JSObject _) implements JSObject {
  external int get id;
  external web.ImageBitmap? get image;
  external String? get error;
  external bool? get alive;
}

final Map<int, Completer<web.ImageBitmap>> _jobs = {};
final Map<int, void Function()> _alive = {};
int _lastId = 0;

/// `null` when the browser does not let the worker start.
web.Worker? _worker = _start();

web.Worker? _start() {
  try {
    final blob = web.Blob([_source.toJS].toJS, web.BlobPropertyBag(type: 'text/javascript'));
    return web.Worker(web.URL.createObjectURL(blob).toJS)
      ..onmessage = _onAnswer.toJS
      ..onerror = _onBroken.toJS;
  } catch (_) {
    return null;
  }
}

void _onAnswer(web.MessageEvent event) {
  final answer = event.data! as _Answer;
  if (answer.alive ?? false) return _alive[answer.id]?.call();
  final job = _jobs.remove(answer.id);
  final image = answer.image;
  if (job == null) {
    image?.close();
  } else if (image != null) {
    job.complete(image);
  } else {
    job.completeError(StateError('photo: ${answer.error}'));
  }
}

void _onBroken(web.Event event) {
  _worker?.terminate();
  _worker = null;
  final jobs = [..._jobs.values];
  _jobs.clear();
  for (final job in jobs) {
    job.completeError(StateError('photo worker is broken'));
  }
}

Future<ui.Image> fetchPhoto(
  Uri uri, {
  Map<String, String>? headers,
  Uint8List? body,
  required Future<void> abort,
  required void Function() alive,
}) async {
  final worker = _worker;
  if (worker == null) return main_thread.fetchPhoto(uri, headers: headers, body: body, abort: abort, alive: alive);

  final id = ++_lastId;
  final job = _jobs[id] = Completer<web.ImageBitmap>();
  _alive[id] = alive;
  unawaited(
    abort.then((_) {
      if (_jobs.remove(id) == null) return;
      worker.postMessage({'id': id}.jsify());
      job.completeError(StateError('photo: aborted'));
    }),
  );
  // A worker made of a blob has no address to resolve a relative one.
  worker.postMessage(
    {'id': id, 'uri': Uri.base.resolveUri(uri).toString(), 'headers': ?headers, 'body': ?body}.jsify(),
  );
  try {
    return await ui_web.createImageFromImageBitmap(await job.future);
  } finally {
    _alive.remove(id);
  }
}
