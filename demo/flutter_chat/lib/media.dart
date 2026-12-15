import 'dart:typed_data';

const mib = 1024 * 1024;
const sampleRate = 16000;
const recordingSeconds = 60;

abstract interface class Media {
  Future<MediaFile?> pick({required bool image});
  Future<void> startRecording();
  MediaFile stopRecording();
  Future<void> play(Uint8List audio);
  void stopPlaying();
  void dispose();
}

class MediaFile {
  MediaFile(this.type, this.bytes) {
    final signature = switch (type) {
      'image/jpeg' => const [255, 216, 255],
      'image/png' => const [137, 80, 78, 71, 13, 10, 26, 10],
      'audio/mpeg' || 'audio/wav' => const <int>[],
      _ => throw const FormatException(),
    };
    if (bytes.length <= signature.length ||
        bytes.length > (isImage ? mib : 5 * mib)) {
      throw const FormatException();
    }
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) throw const FormatException();
    }
  }

  final String type;
  final Uint8List bytes;
  bool get isImage => type.startsWith('image/');
}

Uint8List encodeWav(Float32List samples) {
  if (samples.isEmpty) throw const FormatException();
  final size = samples.length * 2;
  final data = ByteData(44 + size);
  final bytes = data.buffer.asUint8List();
  void tag(int offset, String text) => bytes.setAll(offset, text.codeUnits);
  tag(0, 'RIFF');
  data.setUint32(4, size + 36, Endian.little);
  tag(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, size, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final value = (samples[i] * 32768).round().clamp(-32768, 32767);
    data.setInt16(44 + 2 * i, value, Endian.little);
  }
  return bytes;
}
