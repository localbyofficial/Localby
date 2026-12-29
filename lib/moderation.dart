part of 'main.dart';

// Public Worker origin only. Never put any secret here.
const _moderationOrigin = 'https://localby-moderation.localby.workers.dev';
class _SafetyError implements Exception {
  const _SafetyError(this.message);
  final String message;
}

Future<void> _checkLocalbyText(String text) async {
  const retry = _SafetyError('Safety check unavailable. Please try again shortly.');
  const blocked = _SafetyError('Please remove abusive or inappropriate language and try again.');
  if (containsAbuse(text)) throw blocked;
  if (text.trim().isEmpty || text.length > 700) throw retry;
  final origin = Uri.tryParse(_moderationOrigin);
  if (origin == null || origin.scheme != 'https' ||
      !origin.host.endsWith('.workers.dev') || origin.userInfo.isNotEmpty ||
      origin.hasQuery || origin.hasFragment || origin.hasPort ||
      (origin.path.isNotEmpty && origin.path != '/')) {
    throw retry;
  }
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw retry;
  final client = http.Client();
  try {
    final token = await user.getIdToken().timeout(const Duration(seconds: 6));
    if (token == null || token.isEmpty) throw retry;
    final request = http.Request('POST', origin.resolve('/check'))
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..bodyBytes = utf8.encode(jsonEncode({'text':text}));
    final response = await client.send(request).then((s) => http.Response.fromStream(s))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 429) {
      throw const _SafetyError('Safety check limit reached. Please try again later.');
    }
    if (response.statusCode != 200 || FirebaseAuth.instance.currentUser?.uid != user.uid) throw retry;
    final data = jsonDecode(response.body);
    if (data is! Map) throw retry;
    if (data['decision'] == 'block') throw blocked;
    if (data['decision'] != 'allow') throw retry;
  } on _SafetyError {
    rethrow;
  } catch (_) {
    throw retry;
  } finally {
    client.close();
  }
}
