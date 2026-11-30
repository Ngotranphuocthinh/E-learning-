import 'package:flutter/material.dart';

import '../hub.dart';
import '../models.dart';
import 'widgets.dart';

class InboxScreen extends StatefulWidget {
  final NotiHub hub;
  const InboxScreen({super.key, required this.hub});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  String _filter = 'all';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final q = _query.toLowerCase();
        final list = hub.inbox
            .where((n) => (_filter == 'all' || n.ch == _filter) && (q.isEmpty || '${n.title} ${n.body}'.toLowerCase().contains(q)))
            .toList();
        final scheme = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(child: Text('${hub.unread} chưa đọc', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              if (hub.unread > 0) TextButton(onPressed: hub.markAllRead, child: const Text('Đọc tất cả')),
            ]),
            const SizedBox(height: 8),
            TextField(
              decoration: InputDecoration(
                hintText: 'Tìm thông báo…',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final c in ['all', ...hub.channels])
                ChoiceChip(
                  label: Text(c == 'all' ? 'Tất cả' : c),
                  selected: _filter == c,
                  onSelected: (_) => setState(() => _filter = c),
                ),
            ]),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  hub.inbox.isEmpty ? 'Chưa có thông báo.\nGiữ app mở, tin mới sẽ hiện ngay tại đây.' : 'Không có thông báo khớp bộ lọc.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (final n in list)
              Card(
                elevation: 0,
                color: hub.isRead(n.id) ? scheme.surface : scheme.primaryContainer.withAlpha(110),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant)),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: ChannelAvatar(n.ch),
                  title: Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: hub.isRead(n.id) ? FontWeight.w500 : FontWeight.w700)),
                  subtitle: Text('${n.ch} · ${n.body}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Text(fmtDate(n.shownAt), style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                  onTap: () => _openDetail(context, n),
                ),
              ),
          ],
        );
      },
    );
  }

  void _openDetail(BuildContext context, Noti n) {
    widget.hub.markRead(n.id, true);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ChannelAvatar(n.ch),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${n.ch} · ${n.aud}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${fmtDate(n.shownAt)} · từ ${n.from}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Text(n.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(n.body, style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 18),
          Row(children: [
            OutlinedButton(
              onPressed: () {
                widget.hub.markRead(n.id, false);
                Navigator.pop(ctx);
              },
              child: const Text('Đánh dấu chưa đọc'),
            ),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
          ]),
        ]),
      ),
    );
  }
}
