import 'package:flutter/material.dart';

import '../hub.dart';
import 'widgets.dart';

class ComposeScreen extends StatefulWidget {
  final NotiHub hub;
  final VoidCallback onSent;
  const ComposeScreen({super.key, required this.hub, required this.onSent});

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final Set<String> _channels = {'Push'};
  String? _aud;
  int _delay = 0;
  int _sampleIndex = 0;

  static const _samples = [
    ['Lịch thi cuối kỳ HK1', 'Lịch thi đã cập nhật trên cổng thông tin, kiểm tra phòng thi trước 01/12.'],
    ['Nghỉ học thứ Hai', 'Lớp nghỉ học thứ Hai, lịch học bù sẽ thông báo sau.'],
    ['Họp nhóm 21 lúc 20h', 'Nhóm 21 họp online lúc 20h tối nay để chốt slide.'],
    ['Mã xác thực 482913', 'Mã OTP có hiệu lực trong 5 phút. Không chia sẻ cho bất kỳ ai.'],
  ];
  static const _delays = {0: 'Gửi ngay', 30: 'Sau 30 giây', 60: 'Sau 1 phút', 300: 'Sau 5 phút'};

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));

  void _submit() {
    final hub = widget.hub;
    final title = _title.text.trim(), body = _body.text.trim();
    if (_channels.isEmpty) return _toast('Chọn ít nhất một kênh gửi');
    if (title.isEmpty || body.isEmpty) return _toast('Nhập tiêu đề và nội dung');
    final aud = _aud ?? hub.all;
    var ok = 0;
    for (final ch in _channels) {
      if (hub.sendNoti(ch: ch, title: title, body: body, aud: aud, delay: _delay)) ok++;
    }
    if (ok > 0) {
      _toast('${_delay > 0 ? 'Đã đưa vào hàng chờ' : 'Đã gửi'} $ok kênh tới $aud');
      _title.clear();
      _body.clear();
      setState(() {});
      widget.onSent();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final aud = _aud ?? hub.all;
        Widget label(String t) => Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 6),
              child: Text(t, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Soạn thông báo',
              subtitle: 'Tin gửi lên server qua WebSocket, server lưu lại và phát tới các thiết bị.',
              children: [
                label('Kênh gửi'),
                Wrap(spacing: 8, children: [
                  for (final c in hub.channels)
                    FilterChip(
                      label: Text(c),
                      selected: _channels.contains(c),
                      onSelected: (v) => setState(() => v ? _channels.add(c) : _channels.remove(c)),
                    ),
                ]),
                label('Tiêu đề'),
                TextField(controller: _title, maxLength: 80, decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), counterText: '')),
                label('Nội dung'),
                TextField(
                  controller: _body,
                  maxLength: 300,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                ),
                label('Người nhận'),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final g in [hub.all, ...hub.groups])
                    ChoiceChip(label: Text(g), selected: aud == g, onSelected: (_) => setState(() => _aud = g)),
                ]),
                label('Lịch gửi'),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final e in _delays.entries)
                    ChoiceChip(label: Text(e.value), selected: _delay == e.key, onSelected: (_) => setState(() => _delay = e.key)),
                ]),
                const SizedBox(height: 18),
                Row(children: [
                  FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.send), label: const Text('Gửi thông báo')),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () {
                      final s = _samples[_sampleIndex++ % _samples.length];
                      _title.text = s[0];
                      _body.text = s[1];
                    },
                    child: const Text('Điền mẫu'),
                  ),
                ]),
              ],
            ),
            SectionCard(
              title: 'Quy tắc gửi',
              subtitle: 'Các cơ chế của Chapter 10, kiểm tra ở server.',
              children: [
                _rule('Giới hạn tốc độ', 'Tối đa ${hub.rateLimit} tin mỗi phút'),
                _rule('Chống trùng', 'Chặn tin giống hệt trên cùng kênh trong 1 phút'),
                _rule('Tôn trọng cài đặt', 'Thiết bị tắt kênh sẽ bỏ qua tin kênh đó'),
                _rule('Gửi theo nhóm', 'Chỉ thiết bị thuộc nhóm được chọn mới nhận'),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _rule(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle, size: 18, color: okColor),
          const SizedBox(width: 8),
          Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$a: ', style: const TextStyle(fontWeight: FontWeight.w600)), TextSpan(text: b)]))),
        ]),
      );
}
