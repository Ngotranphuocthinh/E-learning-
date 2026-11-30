// Kết nối WebSocket tới server.js và giữ toàn bộ trạng thái của app
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';

class NotiHub extends ChangeNotifier {
  // ---------- cấu hình từ server ----------
  List<String> channels = const ['Push', 'SMS', 'Email'];
  List<String> groups = const ['Lớp CNTT K23', 'Nhóm 21', 'Toàn khoa'];
  String all = 'Tất cả thiết bị';
  int rateLimit = 5;

  // ---------- dữ liệu ----------
  List<Noti> notis = [];
  List<Device> devices = [];
  bool connected = false;

  // ---------- thiết bị này ----------
  late String serverUrl;
  late String myId;
  late String myName;
  late String myGroup;
  Map<String, bool> chOn = {'Push': true, 'SMS': true, 'Email': true};
  bool quiet = false;

  final Set<String> _handled = {};
  final Set<String> _got = {};
  final Set<String> _read = {};

  // Sự kiện cho giao diện: tin mới đến, và thông báo ngắn
  final _newNoti = StreamController<Noti>.broadcast();
  final _messages = StreamController<String>.broadcast();
  Stream<Noti> get onNewNoti => _newNoti.stream;
  Stream<String> get onMessage => _messages.stream;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _retryTimer;
  Timer? _ticker;
  bool _firstState = true;
  SharedPreferences? _prefs;

  /// Địa chỉ mặc định: máy ảo Android dùng 10.0.2.2 để gọi tới máy tính.
  static String defaultUrl() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'ws://10.0.2.2:8080';
    return 'ws://localhost:8080';
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    final rnd = Random();
    String randomCode(int n) => List.generate(n, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[rnd.nextInt(32)]).join();
    serverUrl = p.getString('serverUrl') ?? defaultUrl();
    myId = p.getString('myId') ?? 'flutter-${randomCode(8).toLowerCase()}';
    myName = p.getString('myName') ?? 'Điện thoại ${randomCode(4)}';
    myGroup = p.getString('myGroup') ?? groups.first;
    quiet = p.getBool('quiet') ?? false;
    for (final c in channels) {
      chOn[c] = p.getBool('ch_$c') ?? true;
    }
    _handled.addAll(p.getStringList('handled') ?? const []);
    _got.addAll(p.getStringList('got') ?? const []);
    _read.addAll(p.getStringList('read') ?? const []);
    await p.setString('myId', myId);
    await p.setString('myName', myName);

    // Cập nhật đồng hồ đếm ngược của tin hẹn giờ mỗi giây
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (notis.any((n) => n.sentAt == null)) notifyListeners();
    });
    connect();
  }

  // ================= WebSocket =================
  void connect() {
    _retryTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    try {
      final ch = WebSocketChannel.connect(Uri.parse(serverUrl));
      _channel = ch;
      _firstState = true;
      ch.ready.then((_) {
        connected = true;
        notifyListeners();
        _send({'type': 'hello', 'id': myId, 'name': myName, 'group': myGroup});
      }).catchError((_) => _scheduleReconnect());
      _sub = ch.stream.listen(
        (data) => _onData(data),
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (connected) {
      connected = false;
      notifyListeners();
    }
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 2), connect);
  }

  bool _send(Map<String, dynamic> obj) {
    if (!connected || _channel == null) {
      _messages.add('Chưa kết nối tới server');
      return false;
    }
    _channel!.sink.add(jsonEncode(obj));
    return true;
  }

  void _onData(dynamic data) {
    Map<String, dynamic> m;
    try {
      m = jsonDecode(data.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (m['type']) {
      case 'config':
        if (m['channels'] is List) channels = (m['channels'] as List).map((e) => e.toString()).toList();
        if (m['groups'] is List) groups = (m['groups'] as List).map((e) => e.toString()).toList();
        all = (m['all'] ?? all).toString();
        rateLimit = (m['rateLimit'] as num?)?.toInt() ?? rateLimit;
        notifyListeners();
        break;
      case 'state':
        notis = (m['notis'] as List? ?? const []).whereType<Map>().map((e) => Noti.fromJson(Map<String, dynamic>.from(e))).toList();
        devices = (m['devices'] as List? ?? const []).whereType<Map>().map((e) => Device.fromJson(Map<String, dynamic>.from(e))).toList();
        for (final n in notis) {
          if (n.sentAt != null && n.targets.contains(myId)) _receive(n, silent: _firstState);
        }
        _firstState = false;
        notifyListeners();
        break;
      case 'notify':
        if (m['noti'] is Map) _receive(Noti.fromJson(Map<String, dynamic>.from(m['noti'] as Map)), silent: false);
        notifyListeners();
        break;
      case 'result':
        if (m['error'] != null) _messages.add(m['error'].toString());
        break;
    }
  }

  /// Nhận hoặc bỏ qua một tin theo cài đặt kênh, rồi gửi xác nhận (ack).
  void _receive(Noti n, {required bool silent}) {
    if (_handled.contains(n.id)) return;
    final already = n.rec[myId];
    final result = already ?? ((chOn[n.ch] ?? true) ? 'got' : 'skip');
    _handled.add(n.id);
    if (result == 'got') {
      _got.add(n.id);
      if (!silent && already == null && !inQuietHours) _newNoti.add(n);
    }
    _saveSets();
    if (already == null) _send({'type': 'ack', 'id': n.id, 'result': result});
  }

  // ================= Hành động =================
  bool sendNoti({required String ch, required String title, required String body, required String aud, required int delay}) =>
      _send({'type': 'send', 'ch': ch, 'title': title, 'body': body, 'aud': aud, 'delay': delay});

  void retry(String id) {
    if (_send({'type': 'retry', 'id': id})) _messages.add('Đã gửi lại tới thiết bị chưa xác nhận');
  }

  void delete(String id) => _send({'type': 'delete', 'id': id});

  Future<void> setProfile({String? name, String? group}) async {
    if (name != null && name.trim().isNotEmpty) myName = name.trim();
    if (group != null) myGroup = group;
    await _prefs?.setString('myName', myName);
    await _prefs?.setString('myGroup', myGroup);
    _send({'type': 'profile', 'name': myName, 'group': myGroup});
    notifyListeners();
  }

  Future<void> setChannel(String ch, bool on) async {
    chOn[ch] = on;
    await _prefs?.setBool('ch_$ch', on);
    notifyListeners();
  }

  Future<void> setQuiet(bool on) async {
    quiet = on;
    await _prefs?.setBool('quiet', on);
    notifyListeners();
  }

  Future<void> setServerUrl(String url) async {
    serverUrl = url.trim();
    await _prefs?.setString('serverUrl', serverUrl);
    connected = false;
    notifyListeners();
    connect();
  }

  // ================= Hộp thư =================
  List<Noti> get inbox {
    final l = notis.where((n) => _got.contains(n.id)).toList();
    l.sort((a, b) => b.shownAt.compareTo(a.shownAt));
    return l;
  }

  bool isRead(String id) => _read.contains(id);
  int get unread => inbox.where((n) => !_read.contains(n.id)).length;

  void markRead(String id, bool read) {
    read ? _read.add(id) : _read.remove(id);
    _saveSets();
    notifyListeners();
  }

  void markAllRead() {
    for (final n in inbox) {
      _read.add(n.id);
    }
    _saveSets();
    notifyListeners();
  }

  bool get inQuietHours {
    if (!quiet) return false;
    final h = DateTime.now().hour;
    return h >= 22 || h < 7;
  }

  void _saveSets() {
    List<String> last(Set<String> s) => s.length > 300 ? s.toList().sublist(s.length - 300) : s.toList();
    _prefs?.setStringList('handled', last(_handled));
    _prefs?.setStringList('got', last(_got));
    _prefs?.setStringList('read', last(_read));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _retryTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _newNoti.close();
    _messages.close();
    super.dispose();
  }
}
