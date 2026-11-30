import 'package:flutter/material.dart';

const indigo = Color(0xFF4F46E5);
const okColor = Color(0xFF16A34A);
const warnColor = Color(0xFFD97706);
const badColor = Color(0xFFDC2626);

const channelColors = {
  'Push': Color(0xFF4F46E5),
  'SMS': Color(0xFF0891B2),
  'Email': Color(0xFFDB2777),
};

Color colorOf(String ch) => channelColors[ch] ?? indigo;

String two(int n) => n.toString().padLeft(2, '0');
String fmtTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String fmtDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}

class ChannelAvatar extends StatelessWidget {
  final String ch;
  final double size;
  const ChannelAvatar(this.ch, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: colorOf(ch),
        child: Text(ch.isEmpty ? '?' : ch[0], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      );
}

class ChannelTag extends StatelessWidget {
  final String ch;
  const ChannelTag(this.ch, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: colorOf(ch).withAlpha(36), borderRadius: BorderRadius.circular(99)),
        child: Text(ch, style: TextStyle(color: colorOf(ch), fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

/// Thẻ nền trắng bo góc, có tiêu đề và mô tả.
class SectionCard extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;
  const SectionCard({super.key, this.title, this.subtitle, this.trailing, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Row(children: [
                Expanded(child: Text(title!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                if (trailing != null) trailing!,
              ]),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 10),
                child: Text(subtitle!, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Thanh ngang có nhãn và giá trị (dùng cho Phân tích).
class LabeledBar extends StatelessWidget {
  final String label;
  final int value;
  final int max;
  final Color color;
  const LabeledBar({super.key, required this.label, required this.value, required this.max, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: LinearProgressIndicator(
                value: max == 0 ? 0 : value / max,
                minHeight: 14,
                color: color,
                backgroundColor: color.withAlpha(30),
              ),
            ),
          ),
          SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;
  const StatTile({super.key, required this.label, required this.value, this.color, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color)),
          ]),
        ),
      ),
    );
  }
}
