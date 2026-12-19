// Domain models for teams, players and a configured match.
import 'dart:convert';

class Player {
  final String id;
  final String name;
  const Player({required this.id, required this.name});

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
  factory Player.fromJson(Map<String, dynamic> j) =>
      Player(id: j['id'] as String, name: j['name'] as String);
}

class Team {
  final String id;
  final String name;
  final List<Player> players;
  const Team({required this.id, required this.name, required this.players});

  Team copyWith({String? name, List<Player>? players}) => Team(
        id: id,
        name: name ?? this.name,
        players: players ?? this.players,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'players': players.map((p) => p.toJson()).toList(),
      };
  factory Team.fromJson(Map<String, dynamic> j) => Team(
        id: j['id'] as String,
        name: j['name'] as String,
        players: (j['players'] as List)
            .map((e) => Player.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  static String encodeList(List<Team> teams) =>
      jsonEncode(teams.map((t) => t.toJson()).toList());
  static List<Team> decodeList(String s) => (jsonDecode(s) as List)
      .map((e) => Team.fromJson(e as Map<String, dynamic>))
      .toList();
}

enum TossDecision { bat, bowl }

/// Everything chosen in the match-setup flow, ready to start an innings.
class MatchSetup {
  final Team teamA;
  final Team teamB;
  final int overs;
  final String tossWinnerTeamId;
  final TossDecision tossDecision;
  final String strikerId;
  final String nonStrikerId;
  final String bowlerId;
  const MatchSetup({
    required this.teamA,
    required this.teamB,
    required this.overs,
    required this.tossWinnerTeamId,
    required this.tossDecision,
    required this.strikerId,
    required this.nonStrikerId,
    required this.bowlerId,
  });

  /// Which team bats first, derived from the toss.
  Team get battingFirst {
    final winnerBats = tossDecision == TossDecision.bat;
    final winner = tossWinnerTeamId == teamA.id ? teamA : teamB;
    final loser = tossWinnerTeamId == teamA.id ? teamB : teamA;
    return winnerBats ? winner : loser;
  }

  Team get bowlingFirst =>
      battingFirst.id == teamA.id ? teamB : teamA;
}
