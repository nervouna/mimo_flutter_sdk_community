import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'media.dart';

class BrowserMedia implements Media {
  web.AudioContext? _context;
  web.MediaStream? _stream;
  web.AudioWorkletNode? _node;
  Float32List? _samples;
  int _length = 0;
  web.HTMLAudioElement? _player;
  Completer<void>? _ended;
  Completer<void>? _picked;

  @override
  Future<MediaFile?> pick({required bool image}) async {
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = image ? '.jpg,.jpeg,.png' : '.wav,.mp3';
    final picked = _picked = Completer<void>();
    input.onchange = input.oncancel = ((web.Event _) {
      if (!picked.isCompleted) picked.complete();
    }).toJS;
    try {
      input.click();
      await picked.future;
      final file = input.files?.item(0);
      if (file == null) return null;
      if (file.size > (image ? mib : 5 * mib)) throw const FormatException();
      final type = switch (file.name.split('.').last.toLowerCase()) {
        'jpg' || 'jpeg' when image => 'image/jpeg',
        'png' when image => 'image/png',
        'mp3' when !image => 'audio/mpeg',
        'wav' when !image => 'audio/wav',
        _ => throw const FormatException(),
      };
      return MediaFile(
        type,
        (await file.arrayBuffer().toDart).toDart.asUint8List(),
      );
    } finally {
      input.onchange = input.oncancel = null;
      if (_picked == picked) _picked = null;
    }
  }

  @override
  Future<void> startRecording() async {
    final context = _context = web.AudioContext(
      web.AudioContextOptions(sampleRate: sampleRate),
    );
    try {
      await context.resume().toDart;
      await context.audioWorklet.addModule('recorder.js').toDart;
      if (_context != context) return;
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
          .toDart;
      if (_context != context) {
        _stopTracks(stream);
        return;
      }
      _stream = stream;
      final samples = _samples = Float32List(sampleRate * recordingSeconds);
      _length = 0;
      final node = _node = web.AudioWorkletNode(context, 'recorder');
      node.port.onmessage = ((web.MessageEvent event) {
        if (_node != node) return;
        final part = (event.data as JSFloat32Array).toDart;
        final end = (_length + part.length).clamp(0, samples.length);
        samples.setRange(_length, end, part);
        _length = end;
      }).toJS;
      context.createMediaStreamSource(stream).connect(node);
      node.connect(context.destination);
    } catch (_) {
      if (_context == context) _release();
      rethrow;
    }
  }

  void _stopTracks(web.MediaStream stream) {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  void _release() {
    if (_stream case final stream?) _stopTracks(stream);
    _stream = null;
    _node?.port.close();
    _node?.disconnect();
    _node = null;
    _context?.close().toDart.ignore();
    _context = null;
    _samples = null;
  }

  @override
  MediaFile stopRecording() {
    final samples = _samples;
    _release();
    if (samples == null) throw const FormatException();
    return MediaFile(
      'audio/wav',
      encodeWav(Float32List.sublistView(samples, 0, _length)),
    );
  }

  @override
  Future<void> play(Uint8List audio) async {
    final blob = web.Blob(
      [audio.toJS].toJS,
      web.BlobPropertyBag(type: 'audio/wav'),
    );
    final player = _player = web.HTMLAudioElement()
      ..src = web.URL.createObjectURL(blob);
    final ended = _ended = Completer<void>();
    player.onended = ((web.Event _) => stopPlaying()).toJS;
    player.onerror = ((web.Event _) {
      if (!ended.isCompleted) ended.completeError(const FormatException());
    }).toJS;
    try {
      await Future.wait<void>([
        player.play().toDart,
        ended.future,
      ], eagerError: true);
    } finally {
      if (_player == player) stopPlaying();
    }
  }

  @override
  void stopPlaying() {
    final player = _player;
    if (player == null) return;
    _player = null;
    player.onended = player.onerror = null;
    player.pause();
    web.URL.revokeObjectURL(player.src);
    player.removeAttribute('src');
    player.load();
    if (!_ended!.isCompleted) _ended!.complete();
    _ended = null;
  }

  @override
  void dispose() {
    if (_picked case final picked? when !picked.isCompleted) picked.complete();
    _release();
    stopPlaying();
  }
}
