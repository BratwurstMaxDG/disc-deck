import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'lobby.dart';

const firebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyBYZuTiy3zYctuLOqM3JWEjOsm-Y2NXrp8',
  authDomain: 'disc-deck.firebaseapp.com',
  projectId: 'disc-deck',
  storageBucket: 'disc-deck.firebasestorage.app',
  messagingSenderId: '393196261496',
  appId: '1:393196261496:web:2be100c14334d5597d9d8d',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
    FirebaseFirestore.instance.settings = const Settings(
    webExperimentalForceLongPolling: true,
  );
  try {
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  } catch (e) {
    debugPrint('Anmeldung fehlgeschlagen: $e');
  }
  runApp(const DiscDeckApp());
}

class DiscDeckApp extends StatelessWidget {
  const DiscDeckApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Disc Deck',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F6B4A)),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _db = FirebaseFirestore.instance;
  String? _error;
  bool _busy = false;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  Future<void> _addPlayer(String code, {required bool isHost}) async {
    await _db.collection('rooms').doc(code).collection('players').doc(_uid).set({
      'name': _name.text.trim(),
      'isHost': isHost,
      'joinedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Bitte gib zuerst deinen Namen ein.');
      return;
    }
    if (_uid == null) {
      setState(() => _error = 'Anmeldung fehlt. Prüfe in Firebase, ob anonyme Anmeldung aktiv ist.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      String code;
      do {
        code = (1000 + Random().nextInt(9000)).toString();
      } while ((await _db.collection('rooms').doc(code).get()).exists);
      await _db.collection('rooms').doc(code).set({
        'hostId': _uid,
        'status': 'lobby',
        'holes': 9,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _addPlayer(code, isHost: true);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => LobbyPage(code: code)));
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    final code = _code.text.trim();
    if (_name.text.trim().isEmpty || code.length != 4) {
      setState(() => _error = 'Bitte Name und 4-stelligen Code eingeben.');
      return;
    }
    if (_uid == null) {
      setState(() => _error = 'Anmeldung fehlt. Prüfe in Firebase, ob anonyme Anmeldung aktiv ist.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final room = await _db.collection('rooms').doc(code).get();
      if (!room.exists || room.data()?['status'] != 'lobby') {
        setState(() => _error = 'Diese Runde gibt es nicht oder sie läuft schon.');
        return;
      }
      final players = await _db.collection('rooms').doc(code).collection('players').get();
      final already = players.docs.any((d) => d.id == _uid);
      if (!already && players.size >= 8) {
        setState(() => _error = 'Die Runde ist voll (max. 8 Spieler).');
        return;
      }
      await _addPlayer(code, isHost: false);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => LobbyPage(code: code)));
    } catch (e) {
      setState(() => _error = 'Fehler: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Text('Disc Deck', style: Theme.of(context).textTheme.displaySmall),
                const SizedBox(height: 8),
                const Text('Das Kartenspiel für deine Discgolf-Runde.'),
                const SizedBox(height: 24),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Dein Name', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  child: const Text('Runde erstellen'),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: const InputDecoration(labelText: 'Raumcode', border: OutlineInputBorder()),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _join,
                  child: const Text('Beitreten'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

