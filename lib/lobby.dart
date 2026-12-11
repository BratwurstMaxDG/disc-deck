import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'cards.dart';
import 'game.dart';

class LobbyPage extends StatefulWidget {
  final String code;
  const LobbyPage({super.key, required this.code});

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  StreamSubscription? _sub;
  bool _went = false;
  bool _busy = false;
  int _start = 4;
  int _holes = 9;
  String? _error;

  DocumentReference<Map<String, dynamic>> get _room =>
      FirebaseFirestore.instance.collection('rooms').doc(widget.code);

  @override
  void initState() {
    super.initState();
    _sub = _room.snapshots().listen((s) {
      if (s.data()?['status'] == 'game' && !_went && mounted) {
        _went = true;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => GamePage(code: widget.code)),
        );
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _startGame(List<QueryDocumentSnapshot<Map<String, dynamic>>> players) async {
    setState(() { _busy = true; _error = null; });
    try {
      final deck = buildDeck();
      final hands = {for (final p in players) p.id: <String>[]};
      for (var r = 0; r < _start; r++) {
        for (final p in players) {
          drawCard(deck, hands[p.id]!);
        }
      }
      final batch = FirebaseFirestore.instance.batch();
      hands.forEach((uid, h) {
        batch.set(_room.collection('hands').doc(uid), {'cards': h});
      });
      batch.set(_room.collection('private').doc('deck'), {'cards': deck, 'discard': <String>[]});
      batch.update(_room, {'status': 'game', 'holes': _holes, 'startCards': _start, 'hole': 0, 'phase': 'swap'});
      await batch.commit();
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final stream = _room.collection('players').orderBy('joinedAt').snapshots();
    return Scaffold(
      appBar: AppBar(title: const Text('Lobby')),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Fehler: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            final iAmHost = docs.any((d) => d.id == uid && d.data()['isHost'] == true);
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text('Teile diesen Code mit deinen Mitspielern:'),
                const SizedBox(height: 8),
                Center(
                  child: Text(widget.code,
                      style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: 8)),
                ),
                const SizedBox(height: 16),
                Text('Spieler (${docs.length} von 8)', style: Theme.of(context).textTheme.titleMedium),
                for (final d in docs)
                  ListTile(
                    leading: Icon(d.data()['isHost'] == true ? Icons.star : Icons.person),
                    title: Text('${d.data()['name']}${d.id == uid ? ' (du)' : ''}'),
                    subtitle: d.data()['isHost'] == true ? const Text('Host') : null,
                  ),
                const SizedBox(height: 16),
                if (iAmHost) ...[
                  Text('Bahnen: $_holes'),
                  Slider(
                    value: _holes.toDouble(), min: 9, max: 21, divisions: 12, label: '$_holes',
                    onChanged: (v) => setState(() => _holes = v.round()),
                  ),
                  Text('Startkarten: $_start'),
                  Slider(
                    value: _start.toDouble(), min: 2, max: 8, divisions: 6, label: '$_start',
                    onChanged: (v) => setState(() => _start = v.round()),
                  ),
                  FilledButton(
                    onPressed: (_busy || docs.length < 2) ? null : () => _startGame(docs),
                    child: Text(docs.length < 2 ? 'Mindestens 2 Spieler nötig' : 'Spiel starten'),
                  ),
                ] else
                  const Text('Warte, bis der Host das Spiel startet.'),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}