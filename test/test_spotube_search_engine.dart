import 'dart:convert';
import 'dart:io';
import 'package:dart_des/dart_des.dart';

String unescapeHtml(String text) {
  return text
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}

String? decryptSaavnUrl(String? enc) {
  if (enc == null || enc.isEmpty) return null;
  try {
    final key = utf8.encode('38346591');
    final bytes = base64.decode(enc.trim());
    final desECB = DES(key: key, mode: DESMode.ECB, paddingType: DESPaddingType.PKCS5);
    final decryptedBytes = desECB.decrypt(bytes);
    final rawDecryptedUrl = utf8.decode(decryptedBytes).trim();
    if (!rawDecryptedUrl.startsWith('http')) return null;
    return rawDecryptedUrl.replaceAll('_96.mp4', '_320.mp4');
  } catch (_) {
    return null;
  }
}

void main() async {
  final client = HttpClient();
  final queries = ["Arijit Singh", "Taambdi Chaamdi", "FE!N", "Majboor"];

  for (final q in queries) {
    print("\n--- Search Query: '$q' ---");
    final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=${Uri.encodeComponent(q)}';
    final req = await client.getUrl(Uri.parse(url));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    final results = json['results'] as List? ?? [];
    print("Found ${results.length} tracks:");
    for (int i = 0; i < results.length && i < 3; i++) {
      final r = results[i];
      final title = unescapeHtml(r['title'] ?? r['song'] ?? '');
      final artist = unescapeHtml(r['primary_artists'] ?? r['singers'] ?? '');
      final album = unescapeHtml(r['album'] ?? (r['more_info']?['album'] ?? ''));
      final dur = r['duration'] ?? 180;
      final enc = r['encrypted_media_url'] as String? ?? (r['more_info']?['encrypted_media_url'] as String?);
      final streamUrl = decryptSaavnUrl(enc);

      print("  [$i] '$title' by '$artist' ($album) - ${dur}s");
      print("      320kbps Stream: $streamUrl");
    }
  }
  exit(0);
}
