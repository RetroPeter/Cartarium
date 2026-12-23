import 'package:cartarium/core/models.dart';
import 'package:cartarium/pages/library_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('der Ordnername entscheidet über Hörbuch oder Hörspiel', () {
    const drama = (kind: BookKind.audiodrama, unit: AudioUnit.file);
    for (final path in [
      '/audiodramas',
      '/audiodramas/Asterix',
      '/books/Hörspiele',
      r'D:\Medien\Hoerspiele',
      '/volume1/Audio-Drama',
    ]) {
      expect(audioDefaults(path), drama, reason: path);
    }
    for (final path in ['/audiobooks', '/books/Hörbücher/Krimi', '/hoerbuch']) {
      expect(audioDefaults(path), standardAudio, reason: path);
    }
    // Nur ganze Ordnernamen zählen
    for (final path in ['/books', '/books/Krimi', '/Hörspielkritik']) {
      expect(audioDefaults(path), isNull, reason: path);
    }
  });
}
