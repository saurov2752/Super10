// Team/player persistence. MVP uses shared_preferences (JSON).
// Production target: SQLite, introduced with the match event-log in Step 4.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'models.dart';

class TeamRepository extends ChangeNotifier {
  static const _key = 'teams_v1';
  final _uuid = const Uuid();
  List<Team> _teams = [];
  bool _loaded = false;

  List<Team> get teams => List.unmodifiable(_teams);
  bool get loaded => _loaded;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    _teams = raw == null ? [] : Team.decodeList(raw);
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, Team.encodeList(_teams));
    notifyListeners();
  }

  Future<Team> createTeam(String name) async {
    final t = Team(id: _uuid.v4(), name: name.trim(), players: []);
    _teams = [..._teams, t];
    await _persist();
    return t;
  }

  Future<void> renameTeam(String teamId, String name) async {
    _teams = _teams
        .map((t) => t.id == teamId ? t.copyWith(name: name.trim()) : t)
        .toList();
    await _persist();
  }

  Future<void> deleteTeam(String teamId) async {
    _teams = _teams.where((t) => t.id != teamId).toList();
    await _persist();
  }

  Future<void> addPlayer(String teamId, String name) async {
    final player = Player(id: _uuid.v4(), name: name.trim());
    _teams = _teams.map((t) {
      if (t.id != teamId) return t;
      return t.copyWith(players: [...t.players, player]);
    }).toList();
    await _persist();
  }

  Future<void> removePlayer(String teamId, String playerId) async {
    _teams = _teams.map((t) {
      if (t.id != teamId) return t;
      return t.copyWith(
          players: t.players.where((p) => p.id != playerId).toList());
    }).toList();
    await _persist();
  }

  Team? byId(String id) {
    for (final t in _teams) {
      if (t.id == id) return t;
    }
    return null;
  }
}
