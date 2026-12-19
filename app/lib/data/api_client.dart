// REST client for the CricPulse backend (login + create match).
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../engine/models.dart';
import 'backend_config.dart';
import 'engine_json.dart';

class CreatedMatch {
  final String matchId;
  final String overlayToken;
  final String publicSlug;
  const CreatedMatch(this.matchId, this.overlayToken, this.publicSlug);
}

class ApiClient {
  final String base;
  ApiClient({String? base}) : base = base ?? BackendConfig.httpBase;

  Future<String> login(String email, String name) async {
    final res = await http
        .post(Uri.parse('$base/auth/login'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'email': email, 'name': name}))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('login failed: ${res.statusCode}');
    }
    return (jsonDecode(res.body) as Map<String, dynamic>)['token'] as String;
  }

  Future<CreatedMatch> createMatch(
      String token, InningsConfig config, InningsOpen opening) async {
    final res = await http
        .post(Uri.parse('$base/matches'),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'config': configToJson(config),
              'opening': openToJson(opening),
            }))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 201) {
      throw Exception('create match failed: ${res.statusCode}');
    }
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    return CreatedMatch(
      j['matchId'] as String,
      j['overlayToken'] as String,
      j['publicSlug'] as String,
    );
  }
}
