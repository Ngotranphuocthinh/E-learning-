// NotiHub – ứng dụng Flutter nhận và gửi thông báo đa kênh qua WebSocket
// Kết nối tới server.js (dự án NotiHub chạy bằng Node.js)
import 'dart:async';

import 'package:flutter/material.dart';

import 'hub.dart';
import 'models.dart';
import 'screens/analytics_screen.dart';
import 'screens/compose_screen.dart';
import 'screens/inbox_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/status_screen.dart';
import 'screens/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final hub = NotiHub();
  await hub.init();
  runApp(NotiHubApp(hub: hub));
}

class NotiHubApp extends StatelessWidget {
  final NotiHub hub;
  const NotiHubApp({super.key, required this.hub});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: indigo, brightness: b),
          scaffoldBackgroundColor: b == Brightness.light ? const Color(0xFFF1F2F8) : null,
        );
    return MaterialApp(
      title: 'NotiHub',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: HomeShell(hub: hub),
    );
  }
}

class HomeShell extends StatefulWidget {
  final NotiHub hub;
  const HomeShell({super.key, required this.hub});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final StreamSubscription<Noti> _notiSub;
  late final StreamSubscription<String> _msgSub;

  static const _titles = ['Hộp thư', 'Soạn thông báo', 'Trạng thái gửi', 'Phân tích', 'Cài đặt'];

  @override
  void initState() {
    super.initState();
    // Tin mới đến: hiện banner ở đầu màn hình
    _notiSub = widget.hub.onNewNoti.listen(_showBanner);
    // Thông báo ngắn từ server (giới hạn tốc độ, chống trùng…)
    _msgSub = widget.hub.onMessage.listen((t) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
    });
  }

  @override
  void dispose() {
    _notiSub.cancel();
    _msgSub.cancel();
    super.dispose();
  }

  void _showBanner(Noti n) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearMaterialBanners();
    messenger.showMaterialBanner(MaterialBanner(
      leading: ChannelAvatar(n.ch),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        Text('${n.ch} · ${n.body}', maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
      actions: [
        TextButton(
          onPressed: () {
            messenger.hideCurrentMaterialBanner();
            setState(() => _index = 0);
          },
          child: const Text('Xem'),
        ),
      ],
    ));
    Timer(const Duration(seconds: 4), () {
      if (mounted) messenger.hideCurrentMaterialBanner();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    final pages = [
      InboxScreen(hub: hub),
      ComposeScreen(hub: hub, onSent: () => setState(() => _index = 2)),
      StatusScreen(hub: hub),
      AnalyticsScreen(hub: hub),
      SettingsScreen(hub: hub),
    ];
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(_titles[_index], style: const TextStyle(fontWeight: FontWeight.w700)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                avatar: Icon(Icons.circle, size: 10, color: hub.connected ? okColor : warnColor),
                label: Text(hub.connected ? '${hub.devices.length} thiết bị' : 'Mất kết nối'),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(
              icon: Badge(isLabelVisible: hub.unread > 0, label: Text('${hub.unread}'), child: const Icon(Icons.mail_outline)),
              selectedIcon: const Icon(Icons.mail),
              label: 'Hộp thư',
            ),
            const NavigationDestination(icon: Icon(Icons.edit_outlined), selectedIcon: Icon(Icons.edit), label: 'Soạn'),
            const NavigationDestination(icon: Icon(Icons.sync), label: 'Trạng thái'),
            const NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Phân tích'),
            const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Cài đặt'),
          ],
        ),
      ),
    );
  }
}
