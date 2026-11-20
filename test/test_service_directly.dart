import 'package:legit_spotify_app/services/saavn_audio_service.dart';

void main() async {
  final songs = [
    {"title": "Majboor", "artist": "Sheheryar Rehan & Zoha Waseem"},
    {"title": "Gata Only", "artist": "FloyyMenor, Cris MJ"},
    {"title": "Illuminati", "artist": "Sushin Shyam, Dabzee"},
    {"title": "Taambdi Chaamdi", "artist": "Kratex & Shreyas"},
    {"title": "KALYANI 🍁 [ Hindi Version ]", "artist": "Dhanda Nyoliwala"},
    {"title": "Chaleya (Bollywood Hits)", "artist": "Anirudh, Arijit Singh, Shilpa"},
    {"title": "GYM POWER #ALPHA MALE", "artist": "SPINALL, DJ Snake & Äyanna"},
    {"title": "BAILA LENTO", "artist": "sma\$her & MC DA\$ILVA"},
    {"title": "Kohram", "artist": "Dhanda Nyoliwala"},
    {"title": "BRAZILIAN PHONK 🔥", "artist": "Phonk Montagem"},
    {"title": "Tum Hi Ho - I-Pop", "artist": "Mithoon, Arijit Singh"},
    {"title": "FE!N - Baddie Hits", "artist": "Travis Scott, Playboi Carti"},
  ];

  print("Testing real SaavnAudioService.findFullTrack for all ${songs.length} songs...\n");

  for (final s in songs) {
    final title = s['title']!;
    final artist = s['artist']!;
    final result = await SaavnAudioService.findFullTrack(title, artist);
    if (result != null) {
      print("SUCCESS: '$title' by '$artist' => Duration: ${result.duration.inSeconds}s (${(result.duration.inSeconds/60).toStringAsFixed(1)} min)");
      print("   URL: ${result.streamUrl}");
    } else {
      print("FAILED: '$title' by '$artist'");
    }
  }
}
