import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

Stream<String> demoChat(String? mime) => Stream.multi((sink) {
      sink.add('Offline demo · ');
      var sentGreeting = false;
      final timer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
        if (!sentGreeting) {
          sentGreeting = true;
          sink.add(mime == null
              ? 'Hello! '
              : 'Received a ${mime == 'image/png' ? 'PNG' : 'JPEG'} image. ');
        } else {
          timer.cancel();
          sink.add('This reply was generated locally.');
          sink.close();
        }
      });
      sink.onCancel = timer.cancel;
    });

// A short two-note chime, mono 16-bit PCM at 16 kHz.
Uint8List demoWav() {
  const rate = 16000;
  const samples = rate ~/ 2;
  const size = samples * 2;
  final wav = ByteData(44 + size);
  final bytes = wav.buffer.asUint8List();
  void tag(int offset, String text) =>
      bytes.setRange(offset, offset + text.length, text.codeUnits);
  tag(0, 'RIFF');
  wav.setUint32(4, 36 + size, Endian.little);
  tag(8, 'WAVEfmt ');
  wav.setUint32(16, 16, Endian.little);
  wav.setUint16(20, 1, Endian.little);
  wav.setUint16(22, 1, Endian.little);
  wav.setUint32(24, rate, Endian.little);
  wav.setUint32(28, rate * 2, Endian.little);
  wav.setUint16(32, 2, Endian.little);
  wav.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  wav.setUint32(40, size, Endian.little);
  for (var i = 0; i < samples; i++) {
    final hz = i < samples ~/ 2 ? 440 : 660;
    final amplitude = 9000 * sin(2 * pi * i / samples).abs();
    final value = amplitude * sin(2 * pi * hz * i / rate);
    wav.setInt16(44 + 2 * i, value.round(), Endian.little);
  }
  return bytes;
}
