import 'dart:math';

import 'package:flutter/material.dart';

import '../hub.dart';
import '../models.dart';
import 'widgets.dart';

class AnalyticsScreen extends StatelessWidget {
  final NotiHub hub;
  const AnalyticsScreen({super.key, required this.hub});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final sent = hub.notis.where((n) => n.sentAt != null).toList();
        var got = 0, skip = 0, pend = 0;
        for (final n in sent) {
          final s = statusOf(n);
          got += s.got;
          skip += s.skip;
          pend += s.pend;
        }
        final total = got + skip + pend;
        final rate = total == 0 ? 0 : (got * 100 / total).round();
        final byCh = {for (final c in hub.channels) c: sent.where((n) => n.ch == c).length};
        final groups = [hub.all, ...hub.groups];
        final byGrp = {for (final g in groups) g: sent.where((n) => n.aud == g).length};
        final maxCh = byCh.values.fold(1, max);
        final maxGrp = byGrp.values.fold(1, max);
        final scheme = Theme.of(context).colorScheme;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.1,
              children: [
                StatTile(label: 'Đã phát', value: '${sent.length}'),
                StatTile(label: 'Thiết bị trực tuyến', value: '${hub.devices.length}'),
                StatTile(label: 'Tỷ lệ nhận', value: '$rate%', color: okColor),
                StatTile(label: 'Lượt bỏ qua', value: '$skip', color: warnColor),
              ],
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Thông báo theo kênh',
              subtitle: 'Số tin đã phát cho mỗi kênh.',
              children: [for (final e in byCh.entries) LabeledBar(label: e.key, value: e.value, max: maxCh, color: colorOf(e.key))],
            ),
            SectionCard(
              title: 'Thông báo theo nhóm nhận',
              subtitle: 'Số tin gửi tới từng nhóm.',
              children: [for (final e in byGrp.entries) LabeledBar(label: e.key, value: e.value, max: maxGrp, color: indigo)],
            ),
            SectionCard(
              title: '${hub.devices.length} thiết bị đang kết nối',
              subtitle: 'Trình duyệt và điện thoại đang mở NotiHub.',
              children: [
                for (final d in hub.devices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.circle, size: 12, color: okColor),
                    title: Text(d.id == hub.myId ? '${d.name} (bạn)' : d.name),
                    subtitle: Text('${d.group} · đã nhận ${hub.notis.where((n) => n.rec[d.id] == 'got').length} tin'),
                  ),
                if (hub.devices.isEmpty) Text('Chưa có thiết bị.', style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
            Text('Tỷ lệ nhận = lượt đã nhận / tổng lượt được giao.', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ],
        );
      },
    );
  }
}
