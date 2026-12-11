import 'package:flutter/material.dart';

class CardDef {
  final String name, type, text, emoji;
  final int count;
  const CardDef(this.name, this.type, this.count, this.text, this.emoji);
}

const cardCatalog = <CardDef>[
  CardDef('Mulligan', 'boost', 3, 'Ein Wurf ohne Strafe wiederholen', '🔁'),
  CardDef('Rückenwind', 'boost', 2, 'Diese Bahn zählt ein Wurf weniger', '💨'),
  CardDef('Zweite Chance', 'boost', 2, 'Ein verfehlter Putt darf wiederholt werden', '🎯'),
  CardDef('Wunschscheibe', 'boost', 3, 'Scheibe frei wählen, Zwänge ignorieren', '🥏'),
  CardDef('Rückhand-Zwang', 'angriff', 3, 'Gegner muss Rückhand werfen', '↩️'),
  CardDef('Putter-Pflicht', 'angriff', 3, 'Gegner wirft den Abwurf mit dem Putter', '⛳'),
  CardDef('Augen zu', 'angriff', 2, 'Gegner puttet mit geschlossenen Augen', '🙈'),
  CardDef('Einbeinstand', 'angriff', 2, 'Gegner wirft auf einem Bein', '🦩'),
  CardDef('Schwache Hand', 'angriff', 2, 'Gegner wirft mit der ungewohnten Hand', '🤚'),
  CardDef('Kartensperre', 'angriff', 2, 'Gegner bekommt die nächste neue Karte nicht', '🚫'),
  CardDef('Disc-Zwang', 'angriff', 2, 'Du bestimmst die Scheibe, mit der der Gegner diese Bahn wirft', '🥏'),
  CardDef('Disc-Verbot', 'angriff', 2, 'Du bestimmst eine Scheibe, die der Gegner auf der nächsten Bahn nicht benutzen darf', '🚷'),
  CardDef('Rückhand für alle', 'angriff', 1, 'Alle Gegner werfen Rückhand', '↩️'),
  CardDef('Putter für alle', 'angriff', 1, 'Alle Gegner werfen mit dem Putter', '⛳'),
  CardDef('Einbeinstand für alle', 'angriff', 1, 'Alle Gegner werfen auf einem Bein', '🦩'),
  CardDef('Schild', 'schutz', 3, 'Blockt den ersten Angriff auf dich in dieser Bahn', '🛡️'),
  CardDef('Spiegel', 'schutz', 2, 'Wirft einen Angriff auf den Angreifer zurück', '🪞'),
  CardDef('Score-Tausch', 'chaos', 1, 'Bahnergebnis mit einem Gegner tauschen', '🔀'),
  CardDef('Kartentausch', 'chaos', 2, 'Handkarte mit einem Gegner tauschen', '🃏'),
  CardDef('Robin Hood', 'chaos', 1, 'Führender +1, Letzter −1', '🏹'),
  CardDef('Kartenraub', 'chaos', 2, 'Zieh blind eine Karte vom Gegner', '🫳'),
  CardDef('Challenge', 'challenge', 5, 'Aufgabe schaffen: Karte ziehen. Sonst +1 Strafwurf', '⚡'),
];

CardDef cardByName(String n) => cardCatalog.firstWhere((c) => c.name == n);

bool isSimple(String name) {
  final t = cardByName(name).type;
  return t == 'boost' || t == 'angriff' || t == 'schutz';
}

bool needsTarget(String n) {
  if (n.endsWith('für alle')) return false;
  return cardByName(n).type == 'angriff' ||
      n == 'Kartenraub' ||
      n == 'Kartentausch' ||
      n == 'Score-Tausch';
}

List<String> buildDeck() {
  final d = <String>[];
  for (final c in cardCatalog) {
    for (var i = 0; i < c.count; i++) {
      d.add(c.name);
    }
  }
  d.shuffle();
  return d;
}

/// Zieht eine Karte. Boost, Angriff und Schutz nur einmal pro Hand.
void drawCard(List<String> deck, List<String> hand) {
  final aside = <String>[];
  while (deck.isNotEmpty) {
    final c = deck.removeLast();
    if (isSimple(c) && hand.contains(c)) {
      aside.add(c);
      continue;
    }
    hand.add(c);
    break;
  }
  deck.insertAll(0, aside);
}

String typeLabel(String t) => const {
      'boost': 'Boost',
      'angriff': 'Angriff',
      'schutz': 'Schutz',
      'chaos': 'Chaos',
      'challenge': 'Challenge',
    }[t]!;

Color typeColor(String t) {
  switch (t) {
    case 'boost':
      return const Color(0xFF1F8A70);
    case 'angriff':
      return const Color(0xFFD4492E);
    case 'schutz':
      return const Color(0xFF2F6FB5);
    case 'chaos':
      return const Color(0xFF8A4FB3);
    default:
      return const Color(0xFFC58A00);
  }
}