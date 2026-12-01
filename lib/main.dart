// =====================================================
//  VOICE CALL - TAHAP 3: SUARA (WebRTC)
//  Simpan di repo dengan path: lib/main.dart
//  (timpa file main.dart yang lama)
// =====================================================
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

// ================== PENGATURAN (EDIT DI SINI) ==================
// Alamat server signaling (tunnel Cloudflare dari Termux).
// Alamat ini juga bisa diubah langsung di aplikasi tanpa build ulang.
const String kServerUrl =
    'https://pest-idle-bangkok-principal.trycloudflare.com';

// Nama room awal. Dua HP harus pakai nama room yang SAMA.
const String kDefaultRoom = 'room1';

// Server STUN/TURN untuk menembus NAT.
// STUN Google gratis cukup untuk WiFi yang sama atau jaringan yang ramah.
// Kalau di data seluler koneksi suara gagal, tambahkan server TURN
// di bawah ini (hapus tanda // di depan baris TURN lalu isi datanya).
const Map<String, dynamic> kIceConfig = {
  'iceServers': [
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    // {'urls': 'turn:ALAMAT_TURN:3478', 'username': 'USER', 'credential': 'PASSWORD'},
  ],
  'sdpSemantics': 'unified-plan',
};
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
  RTCPeerConnection? _pc;
  MediaStream? _localStream;

  // ICE candidate yang datang sebelum remote description siap
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteSet = false;

  bool _inRoom = false; // sudah masuk room
  bool _inCall = false; // suara sudah tersambung
  bool _muted = false;
  bool _speaker = true;
  bool _cleaning = false;
  String _status = 'Belum terhubung';

  // ---------------------- util ----------------------
  void _log(String text) {
    if (!mounted) return;
    final t = TimeOfDay.now();
    final time =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => _logs.insert(0, '[$time] $text'));
  }

  void _setStatus(String s) {
    if (!mounted) return;
    setState(() => _status = s);
  }

  // ---------------------- masuk room ----------------------
  Future<void> _join() async {
    final url = _serverCtl.text.trim();
    final room = _roomCtl.text.trim();
    if (url.isEmpty || room.isEmpty) {
      _log('Alamat server dan nama room tidak boleh kosong');
      return;
    }

    _setStatus('Menyiapkan mikrofon...');
    try {
      _localStream = await navigator.mediaDevices
          .getUserMedia({'audio': true, 'video': false});
    } catch (e) {
      _log('Mikrofon gagal atau izin ditolak: $e');
      _setStatus('Izin mikrofon ditolak');
      return;
    }
    _log('Mikrofon siap');

    _connectSocket(url, room);
  }

  void _connectSocket(String url, String room) {
    _socket?.dispose();
    _setStatus('Menghubungkan ke server...');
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
      _log('Terhubung ke server');
      s.emit('join', room);
    });

    s.onConnectError((e) {
      _log('Gagal connect: $e');
      _cleanup();
    });

    s.onDisconnect((_) {
      if (_cleaning || _socket == null) return;
      _log('Terputus dari server');
      _cleanup();
    });

    s.on('joined', (r) {
      if (mounted) setState(() => _inRoom = true);
      _log('Masuk room: $r');
      _setStatus('Menunggu lawan bicara...');
    });

    // Ada orang baru masuk -> kita yang menelepon (bikin offer)
    s.on('peer-joined', (_) async {
      _log('Lawan bicara masuk, memulai panggilan...');
      _setStatus('Menyambungkan suara...');
      await _startCall();
    });

    s.on('signal', (data) => _onSignal(data));

    s.on('peer-left', (_) async {
      _log('Lawan bicara keluar');
      await _closePeer();
      _setStatus('Menunggu lawan bicara...');
    });

    s.on('room-full', (_) {
      _log('Room penuh (maksimal 2 orang)');
      _cleanup();
    });

    s.connect();
    _socket = s;
  }

  // ---------------------- WebRTC ----------------------
  Future<void> _createPeer() async {
    // reset DULU (sebelum await) supaya candidate yang datang tidak hilang
    _remoteSet = false;
    _pendingCandidates.clear();
    await _closePeer(resetFlags: false);

    final pc = await createPeerConnection(kIceConfig);
    _pc = pc;

    for (final track in _localStream!.getAudioTracks()) {
      await pc.addTrack(track, _localStream!);
    }

    pc.onIceCandidate = (RTCIceCandidate c) {
      if (c.candidate == null) return;
      _socket?.emit('signal', {
        'type': 'candidate',
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };

    pc.onIceConnectionState = (RTCIceConnectionState st) {
      _log('ICE: $st');
    };

    pc.onConnectionState = (RTCPeerConnectionState st) {
      _log('Koneksi: $st');
      if (st == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        if (mounted) setState(() => _inCall = true);
        _setStatus('Tersambung - silakan bicara');
        Helper.setSpeakerphoneOn(_speaker);
      } else if (st == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        if (mounted) setState(() => _inCall = false);
        _setStatus('Suara gagal tersambung (mungkin butuh TURN)');
      }
    };

    // Suara lawan bicara otomatis diputar, tidak perlu renderer
    pc.onTrack = (RTCTrackEvent e) {
      _log('Audio lawan bicara diterima');
    };
  }

  // Dipanggil oleh orang yang sudah lebih dulu ada di room
  Future<void> _startCall() async {
    try {
      await _createPeer();
      final offer = await _pc!.createOffer();
      await _pc!.setLocalDescription(offer);
      _socket?.emit('signal', {'type': 'offer', 'sdp': offer.sdp});
    } catch (e) {
      _log('Gagal memulai panggilan: $e');
    }
  }

  Future<void> _onSignal(dynamic data) async {
    try {
      final m = Map<String, dynamic>.from(data as Map);
      final type = m['type'];

      if (type == 'offer') {
        await _createPeer();
        await _pc!.setRemoteDescription(
            RTCSessionDescription(m['sdp'] as String?, 'offer'));
        _remoteSet = true;
        await _flushCandidates();
        final answer = await _pc!.createAnswer();
        await _pc!.setLocalDescription(answer);
        _socket?.emit('signal', {'type': 'answer', 'sdp': answer.sdp});
        _setStatus('Menyambungkan suara...');
      } else if (type == 'answer') {
        await _pc?.setRemoteDescription(
            RTCSessionDescription(m['sdp'] as String?, 'answer'));
        _remoteSet = true;
        await _flushCandidates();
      } else if (type == 'candidate') {
        final c = RTCIceCandidate(
          m['candidate'] as String?,
          m['sdpMid'] as String?,
          m['sdpMLineIndex'] as int?,
        );
        if (_remoteSet && _pc != null) {
          await _pc!.addCandidate(c);
        } else {
          _pendingCandidates.add(c);
        }
      }
    } catch (e) {
      _log('Error signal: $e');
    }
  }

  Future<void> _flushCandidates() async {
    final list = List<RTCIceCandidate>.from(_pendingCandidates);
    _pendingCandidates.clear();
    for (final c in list) {
      await _pc?.addCandidate(c);
    }
  }

  Future<void> _closePeer({bool resetFlags = true}) async {
    final pc = _pc;
    _pc = null;
    if (resetFlags) {
      _remoteSet = false;
      _pendingCandidates.clear();
    }
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    if (mounted) setState(() => _inCall = false);
  }

  // ---------------------- tutup / bersihkan ----------------------
  Future<void> _hangUp() async {
    _socket?.emit('leave');
    await _cleanup();
    _log('Panggilan diakhiri');
  }

  Future<void> _cleanup() async {
    if (_cleaning) return;
    _cleaning = true;

    final s = _socket;
    _socket = null;
    s?.dispose();

    await _closePeer();

    final ls = _localStream;
    _localStream = null;
    if (ls != null) {
      for (final t in ls.getTracks()) {
        try {
          await t.stop();
        } catch (_) {}
      }
      try {
        await ls.dispose();
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _inRoom = false;
        _inCall = false;
        _muted = false;
        _status = 'Belum terhubung';
      });
    }
    _cleaning = false;
  }

  // ---------------------- kontrol ----------------------
  void _toggleMute() {
    final tracks = _localStream?.getAudioTracks();
    if (tracks == null || tracks.isEmpty) return;
    setState(() => _muted = !_muted);
    tracks.first.enabled = !_muted;
  }

  void _toggleSpeaker() {
    setState(() => _speaker = !_speaker);
    Helper.setSpeakerphoneOn(_speaker);
  }

  @override
  void dispose() {
    _cleanup();
    _serverCtl.dispose();
    _roomCtl.dispose();
    super.dispose();
  }

  // ---------------------- tampilan ----------------------
  @override
  Widget build(BuildContext context) {
    final busy = _inRoom;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice Call'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(
              Icons.circle,
              size: 14,
              color: _inCall
                  ? Colors.greenAccent
                  : (_inRoom ? Colors.orangeAccent : Colors.redAccent),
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
              enabled: !busy,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Alamat server',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _roomCtl,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Nama room',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Icon(
                    _inCall ? Icons.call : Icons.phone_in_talk_outlined,
                    size: 40,
                    color: _inCall ? Colors.greenAccent : Colors.white54,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _status,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!busy)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _join,
                  icon: const Icon(Icons.call),
                  label: const Text('Masuk & Telepon'),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleMute,
                      icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                      label: Text(_muted ? 'Unmute' : 'Mute'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleSpeaker,
                      icon: Icon(_speaker ? Icons.volume_up : Icons.hearing),
                      label: Text(_speaker ? 'Speaker' : 'Earpiece'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                      ),
                      onPressed: _hangUp,
                      icon: const Icon(Icons.call_end),
                      label: const Text('Akhiri'),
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
                  child: Text(_logs[i], style: const TextStyle(fontSize: 12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
