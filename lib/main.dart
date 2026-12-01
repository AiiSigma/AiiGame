// =====================================================
//  VOICE CALL - TAHAP 2: TES KONEKSI KE SERVER
//  Simpan di repo dengan path: lib/main.dart
// =====================================================
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

// ================== PENGATURAN (EDIT DI SINI) ==================
// Alamat server signaling (Termux).
// Satu WiFi/hotspot : http://192.168.x.x:3000
// Pakai tunnel      : https://xxxx.trycloudflare.com
// Alamat ini juga bisa diubah langsung di aplikasi tanpa build ulang.
const String kServerUrl = 'https://pest-idle-bangkok-principal.trycloudflare.com';

// Nama room awal. Dua HP harus pakai nama room yang SAMA.
const String kDefaultRoom = 'room1';
// ===============================================================

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Voice Call',
      theme: ThemeData.dark(useMaterial3: true),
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
  final _serverCtl = TextEditingController(text: kServerUrl);
  final _roomCtl = TextEditingController(text: kDefaultRoom);
  final List<String> _logs = [];
  IO.Socket? _socket;
  bool _connected = false;

  void _log(String text) {
    if (!mounted) return;
    final t = TimeOfDay.now();
    final time =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => _logs.insert(0, '[$time] $text'));
  }

  void _connect() {
    _socket?.dispose();
    final url = _serverCtl.text.trim();
    final room = _roomCtl.text.trim();
    if (url.isEmpty || room.isEmpty) {
      _log('Alamat server dan nama room tidak boleh kosong');
      return;
    }

    _log('Menghubungkan ke $url ...');
    final s = IO.io(
      url,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .disableReconnection()
          .setTimeout(8000)
          .build(),
    );

    s.onConnect((_) {
      if (mounted) setState(() => _connected = true);
      _log('Terhubung ke server');
      s.emit('join', room);
    });
    s.onConnectError((e) {
      if (mounted) setState(() => _connected = false);
      _log('Gagal connect: $e');
    });
    s.onDisconnect((_) {
      if (mounted) setState(() => _connected = false);
      _log('Terputus dari server');
    });
    s.on('joined', (r) => _log('Masuk room: $r'));
    s.on('peer-joined', (_) => _log('Ada lawan bicara masuk room'));
    s.on('peer-left', (_) => _log('Lawan bicara keluar'));
    s.on('room-full', (_) => _log('Room penuh (maksimal 2 orang)'));

    s.connect();
    _socket = s;
  }

  void _disconnect() {
    _socket?.emit('leave');
    _socket?.dispose();
    _socket = null;
    setState(() => _connected = false);
    _log('Keluar dari room');
  }

  @override
  void dispose() {
    _socket?.dispose();
    _serverCtl.dispose();
    _roomCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice Call - Tes Koneksi'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(
              Icons.circle,
              size: 14,
              color: _connected ? Colors.greenAccent : Colors.redAccent,
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _serverCtl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Alamat server',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _roomCtl,
              decoration: const InputDecoration(
                labelText: 'Nama room',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _connected ? null : _connect,
                    child: const Text('Connect'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _connected ? _disconnect : null,
                    child: const Text('Putus'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Log:', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: ListView.builder(
                itemCount: _logs.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(_logs[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
