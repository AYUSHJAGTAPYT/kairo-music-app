import 'package:flutter_test/flutter_test.dart';
import 'package:legit_spotify_app/services/lyrics_service.dart';

void main() {
  test('LyricsService parses LRC strings correctly', () {
    const sampleLrc = '''
[00:06.92] Ay, Fonsi! D.Y.
[00:10.99] Ohhh, oh, no, oh, no, oh
[00:15.03] Hey, yeah
[01:05.50] Despacito
''';

    final lines = LyricsService.parseLrc(sampleLrc);
    expect(lines.length, equals(4));
    expect(lines[0].text, equals('Ay, Fonsi! D.Y.'));
    expect(lines[0].time.inMilliseconds, equals(6920));
    expect(lines[1].time.inMilliseconds, equals(10990));
    expect(lines[3].time.inMilliseconds, equals(65500));
    expect(lines[3].text, equals('Despacito'));
  });

  test('LyricsService live fetch from LRCLIB for Despacito', () async {
    final lyrics = await LyricsService.instance.getLyrics(
      title: 'Despacito',
      artist: 'Luis Fonsi',
      duration: const Duration(seconds: 228),
    );

    expect(lyrics, isNotNull);
    expect(lyrics!.isNotEmpty, isTrue);
    expect(lyrics.isSynced, isTrue);
    expect(lyrics.lines.any((l) => l.text.toLowerCase().contains('despacito')), isTrue);
  });
}
