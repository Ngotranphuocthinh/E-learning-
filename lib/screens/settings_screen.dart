import 'package:flutter/material.dart';

import '../hub.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  final NotiHub hub;
  const SettingsScreen({super.key, required this.hub});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _name = TextEditingController(text: widget.hub.myName);
  late final TextEditingController _url = TextEditingController(text: widget.hub.serverUrl);

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  void _toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final border = OutlineInputBorder(borderRadius: BorderRadius.circular(12));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Kết nối server',
              subtitle: hub.connected ? 'Đang kết nối tới ${hub.serverUrl}' : 'Chưa kết nối. Kiểm tra server.js đã chạy và địa chỉ đúng.',
              trailing: Icon(Icons.circle, size: 12, color: hub.connected ? okColor : warnColor),
              children: [
                TextField(controller: _url, decoration: InputDecoration(labelText: 'Địa chỉ WebSocket', border: border, isDense: true)),
                const SizedBox(height: 8),
                Text(
                  'Máy ảo Android: ws://10.0.2.2:8080 · Điện thoại thật: ws://<IP máy tính>:8080 · Web/Windows: ws://localhost:8080',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: () {
                    hub.setServerUrl(_url.text);
                    _toast('Đang kết nối lại…');
                  },
                  child: const Text('Kết nối lại'),
                ),
              ],
            ),
            SectionCard(
              title: 'Thiết bị này',
              children: [
                TextField(
                  controller: _name,
                  maxLength: 30,
                  decoration: InputDecoration(labelText: 'Tên hiển thị', border: border, isDense: true, counterText: ''),
                  onSubmitted: (v) {
                    hub.setProfile(name: v);
                    _toast('Đã lưu tên');
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: hub.groups.contains(hub.myGroup) ? hub.myGroup : null,
                  decoration: InputDecoration(labelText: 'Nhóm', border: border, isDense: true),
                  items: [for (final g in hub.groups) DropdownMenuItem(value: g, child: Text(g))],
                  onChanged: (g) {
                    if (g == null) return;
                    hub.setProfile(name: _name.text, group: g);
                    _toast('Đã chuyển sang $g');
                  },
                ),
              ],
            ),
            SectionCard(
              title: 'Kênh nhận',
              subtitle: 'Tắt một kênh thì tin của kênh đó sẽ bị bỏ qua.',
              children: [
                for (final c in hub.channels)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c == 'Push' ? 'Thông báo đẩy (Push)' : c == 'SMS' ? 'Tin nhắn SMS' : 'Email'),
                    value: hub.chOn[c] ?? true,
                    onChanged: (v) => hub.setChannel(c, v),
                  ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Giờ yên lặng (22:00 – 07:00)'),
                  subtitle: const Text('Tin vẫn vào hộp thư nhưng không bật thông báo'),
                  value: hub.quiet,
                  onChanged: hub.setQuiet,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
