import 'package:flutter/material.dart';

import '../hub.dart';
import '../models.dart';
import 'widgets.dart';

class StatusScreen extends StatefulWidget {
  final NotiHub hub;
  const StatusScreen({super.key, required this.hub});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  SendState _tab = SendState.sent;

  static const _labels = {
    SendState.queue: 'Đang chờ',
    SendState.sent: 'Đã gửi',
    SendState.failed: 'Chưa xác nhận',
  };

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final all = [for (final n in hub.notis) (n: n, s: statusOf(n))];
        final list = all.where((x) => x.s.state == _tab).toList();
        final scheme = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              for (final st in SendState.values) ...[
                Expanded(
                  child: StatTile(
                    label: _labels[st]!,
                    value: '${all.where((x) => x.s.state == st).length}',
                    selected: _tab == st,
                    color: st == SendState.failed ? badColor : null,
                    onTap: () => setState(() => _tab = st),
                  ),
                ),
                if (st != SendState.values.last) const SizedBox(width: 8),
              ],
            ]),
            const SizedBox(height: 12),
            SectionCard(
              title: _labels[_tab],
              subtitle: 'Tính từ xác nhận (ack) mỗi thiết bị gửi về server. Xanh: đã nhận, cam: bỏ qua theo cài đặt.',
              children: [
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: Text('Không có thông báo ở mục này.', style: TextStyle(color: scheme.onSurfaceVariant))),
                  ),
                for (final x in list) _row(context, x.n, x.s),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, Noti n, NotiStatus s) {
    final hub = widget.hub;
    final scheme = Theme.of(context).colorScheme;
    final total = s.total == 0 ? 1 : s.total;
    final now = DateTime.now().millisecondsSinceEpoch;
    final timeText = s.state == SendState.queue
        ? 'Phát lúc ${fmtTime(n.sendAt)} (còn ${((n.sendAt - now) / 1000).ceil().clamp(0, 99999)} giây)'
        : fmtTime(n.sentAt!);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ChannelTag(n.ch),
        ]),
        const SizedBox(height: 2),
        Text('${n.aud} · $timeText', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        if (s.state != SendState.queue) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(children: [
                // Chỉ vẽ phần có giá trị > 0 (flex phải lớn hơn 0)
                if (s.got > 0) Expanded(flex: s.got * 1000 ~/ total, child: Container(color: okColor)),
                if (s.skip > 0) Expanded(flex: s.skip * 1000 ~/ total, child: Container(color: warnColor)),
                if (s.pend > 0 || s.total == 0)
                  Expanded(flex: s.total == 0 ? 1 : s.pend * 1000 ~/ total, child: Container(color: scheme.primaryContainer)),
              ]),
            ),
          ),
          const SizedBox(height: 4),
          Text('Nhận ${s.got} · Bỏ qua ${s.skip} · Chờ ${s.pend}', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        ],
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          if (s.pend > 0 && n.sentAt != null) OutlinedButton(onPressed: () => hub.retry(n.id), child: const Text('Gửi lại')),
          TextButton(onPressed: () => hub.delete(n.id), style: TextButton.styleFrom(foregroundColor: badColor), child: const Text('Xoá')),
        ]),
      ]),
    );
  }
}
