import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'cards.dart';

typedef Player = QueryDocumentSnapshot<Map<String, dynamic>>;

class GamePage extends StatefulWidget {
  final String code;
  const GamePage({super.key, required this.code});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  late final DocumentReference<Map<String, dynamic>> room =
      FirebaseFirestore.instance.collection('rooms').doc(widget.code);
  StreamSubscription? _roomSub, _playersSub;
  Map<String, dynamic> _room = {};
  List<Player> _players = [];
  bool _working = false;
  final Set<int> _swapSel = {};
  int? _pick;
  String? _target;
  String? _error;

  @override
  void initState() {
    super.initState();
    _roomSub = room.snapshots().listen((s) {
      _room = s.data() ?? {};
      _autopilot();
    });
    _playersSub = room.collection('players').orderBy('joinedAt').snapshots().listen((s) {
      _players = s.docs;
      _autopilot();
    });
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _playersSub?.cancel();
    super.dispose();
  }

  // Nur der Host steuert die Phasen.
  Future<void> _autopilot() async {
    if (_working || _room['hostId'] != uid || _players.isEmpty) return;
    final phase = _room['phase'];
    if (phase == 'swap' && _players.every((p) => p.data()['swapDone'] == true)) {
      _working = true;
      try {
        await room.update({'phase': 'choose'});
      } finally {
        _working = false;
      }
    } else if (phase == 'choose' && _players.every((p) => p.data()['chosen'] == true)) {
      _working = true;
      try {
        await _reveal();
      } catch (e) {
        debugPrint('Aufdecken fehlgeschlagen: $e');
      } finally {
        _working = false;
      }
    }
  }

  Future<void> _reveal() async {
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final r = await tx.get(room);
      if (r.data()?['phase'] != 'choose') return;
      final deckRef = room.collection('private').doc('deck');
      final deckSnap = await tx.get(deckRef);
      final discard = List<String>.from(deckSnap.data()?['discard'] ?? []);
      final writes = <DocumentReference<Map<String, dynamic>>, List<String>>{};
      for (final p in _players) {
        final ps = await tx.get(p.reference);
        final card = ps.data()?['choice']?['card'] as String?;
        if (card == null) continue;
        final hRef = room.collection('hands').doc(p.id);
        final hs = await tx.get(hRef);
        final hand = List<String>.from(hs.data()?['cards'] ?? []);
        if (hand.remove(card)) {
          discard.add(card);
          writes[hRef] = hand;
        }
      }
      writes.forEach((ref, hand) => tx.set(ref, {'cards': hand}));
      tx.update(deckRef, {'discard': discard});
      tx.update(room, {'phase': 'revealed'});
    });
  }

  Future<void> _doSwap() async {
    setState(() => _error = null);
    try {
      final deckRef = room.collection('private').doc('deck');
      final hRef = room.collection('hands').doc(uid);
      final sel = _swapSel.toList();
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final ds = await tx.get(deckRef);
        final hs = await tx.get(hRef);
        final deck = List<String>.from(ds.data()?['cards'] ?? []);
        final cur = List<String>.from(hs.data()?['cards'] ?? []);
        final out = <String>[];
        final keep = <String>[];
        for (var i = 0; i < cur.length; i++) {
          (sel.contains(i) ? out : keep).add(cur[i]);
        }
        for (var i = 0; i < out.length; i++) {
          drawCard(deck, keep);
        }
        deck.addAll(out);
        deck.shuffle();
        tx.set(hRef, {'cards': keep});
        tx.update(deckRef, {'cards': deck});
        tx.update(room.collection('players').doc(uid), {'swapDone': true});
      });
      setState(() => _swapSel.clear());
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    }
  }

  Future<void> _choose(String? card, String? target) async {
    setState(() => _error = null);
    try {
      await room.collection('players').doc(uid).update({
        'chosen': true,
        'choice': {'card': card, 'target': target},
      });
      setState(() {
        _pick = null;
        _target = null;
      });
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    }
  }

  List<Widget> _body(Map<String, dynamic> r, List<Player> players, List<String> hand) {
    final phase = r['phase'] ?? 'swap';
    final hole = (r['hole'] ?? 0) + 1;
    final holes = r['holes'] ?? 9;
    Map<String, dynamic> my = {};
    for (final p in players) {
      if (p.id == uid) my = p.data();
    }
    String nameOf(String? id) {
      for (final p in players) {
        if (p.id == id) return p.data()['name'] ?? '?';
      }
      return '?';
    }

    final w = <Widget>[
      Text('Bahn $hole von $holes', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
    ];
    if (_error != null) {
      w.add(Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)));
    }

    if (phase == 'swap') {
      final done = my['swapDone'] == true;
      final n = players.where((p) => p.data()['swapDone'] == true).length;
      w.add(const Text('Start-Tausch: Tippe bis zu 3 Karten an, die du zufällig gegen neue aus dem Deck tauschen willst. Du kannst auch alle behalten.'));
      w.add(const SizedBox(height: 8));
      for (var i = 0; i < hand.length; i++) {
        w.add(CardTile(
          name: hand[i],
          selected: _swapSel.contains(i),
          onTap: done
              ? null
              : () => setState(() {
                    if (!_swapSel.remove(i) && _swapSel.length < 3) _swapSel.add(i);
                  }),
        ));
      }
      w.add(const SizedBox(height: 8));
      if (done) {
        w.add(Text('Fertig. Warte auf die anderen ($n von ${players.length}).'));
      } else {
        w.add(FilledButton(
          onPressed: _doSwap,
          child: Text(_swapSel.isEmpty ? 'Keine Karte tauschen' : '${_swapSel.length} Karte(n) tauschen'),
        ));
      }
    } else if (phase == 'choose') {
      final done = my['chosen'] == true;
      final n = players.where((p) => p.data()['chosen'] == true).length;
      w.add(const Text('Wähle eine Karte für diese Bahn oder verzichte. Alle Karten werden gleichzeitig aufgedeckt.'));
      w.add(const SizedBox(height: 8));
      for (var i = 0; i < hand.length; i++) {
        w.add(CardTile(
          name: hand[i],
          selected: !done && _pick == i,
          onTap: done
              ? null
              : () => setState(() {
                    _pick = _pick == i ? null : i;
                    _target = null;
                  }),
        ));
      }
      if (done) {
        w.add(Text('Gewählt. Warte auf die anderen ($n von ${players.length}).'));
      } else {
        if (_pick != null && _pick! < hand.length) {
          final name = hand[_pick!];
          if (needsTarget(name)) {
            w.add(const SizedBox(height: 8));
            w.add(const Text('Ziel wählen:'));
            w.add(Wrap(spacing: 8, children: [
              for (final p in players)
                if (p.id != uid)
                  ChoiceChip(
                    label: Text(p.data()['name'] ?? '?'),
                    selected: _target == p.id,
                    onSelected: (_) => setState(() => _target = p.id),
                  ),
            ]));
          }
          final ready = !needsTarget(name) || _target != null;
          final target = needsTarget(name) ? _target : (name.endsWith('für alle') ? 'all' : null);
          w.add(const SizedBox(height: 8));
          w.add(FilledButton(
            onPressed: ready ? () => _choose(name, target) : null,
            child: Text('„$name“ spielen'),
          ));
        }
        w.add(OutlinedButton(
          onPressed: () => _choose(null, null),
          child: const Text('Keine Karte spielen'),
        ));
      }
    } else {
      w.add(Text('Aufgedeckt', style: Theme.of(context).textTheme.titleMedium));
      for (final p in players) {
        final c = p.data()['choice'] as Map<String, dynamic>?;
        final card = c?['card'] as String?;
        final t = c?['target'] as String?;
        if (card == null) {
          w.add(Card(child: ListTile(
            leading: const Icon(Icons.block),
            title: Text('${nameOf(p.id)}: keine Karte'),
          )));
        } else {
          final def = cardByName(card);
          final against = t == 'all' ? 'gegen alle Gegner' : (t != null ? 'gegen ${nameOf(t)}' : '');
          final hitsMe = t == uid || (t == 'all' && p.id != uid);
          w.add(Card(
            color: hitsMe ? Theme.of(context).colorScheme.errorContainer : null,
            child: ListTile(
              leading: Text(def.emoji, style: const TextStyle(fontSize: 28)),
              title: Text('${nameOf(p.id)}: ${def.name} $against'.trim()),
              subtitle: Text(def.text),
            ),
          ));
        }
      }
      w.add(const SizedBox(height: 16));
      w.add(Text('Deine Hand (${hand.length})', style: Theme.of(context).textTheme.titleMedium));
      for (final name in hand) {
        w.add(CardTile(name: name));
      }
      w.add(const SizedBox(height: 16));
      w.add(const Text('Jetzt wird die Bahn gespielt. Ergebnis eintragen und neue Karten ziehen kommt als Nächstes.'));
    }
    return w;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Runde ${widget.code}')),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: room.snapshots(),
          builder: (context, rs) {
            final r = rs.data?.data() ?? {};
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: room.collection('players').orderBy('joinedAt').snapshots(),
              builder: (context, ps) {
                final players = ps.data?.docs ?? [];
                return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: room.collection('hands').doc(uid).snapshots(),
                  builder: (context, hs) {
                    if (hs.hasError) return Center(child: Text('Fehler: ${hs.error}'));
                    if (!hs.hasData || !ps.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final hand = List<String>.from(hs.data!.data()?['cards'] ?? []);
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: _body(r, players, hand),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class CardTile extends StatelessWidget {
  final String name;
  final bool selected;
  final VoidCallback? onTap;
  const CardTile({super.key, required this.name, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = cardByName(name);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: selected
          ? RoundedRectangleBorder(
              side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 3),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 8, color: typeColor(c.type)),
            Expanded(
              child: ListTile(
                onTap: onTap,
                leading: Text(c.emoji, style: const TextStyle(fontSize: 28)),
                title: Text(c.name),
                subtitle: Text('${typeLabel(c.type)} · ${c.text}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}