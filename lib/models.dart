// Mô hình dữ liệu dùng chung với server.js

/// Trạng thái của một thông báo trên các thiết bị được giao.
enum SendState { queue, sent, failed }

class Noti {
  final String id;
  final String ch;
  final String title;
  final String body;
  final String aud;
  final String from;
  final int at;
  final int sendAt;
  final int? sentAt;
  final List<String> targets;
  final Map<String, String> rec;

  const Noti({
    required this.id,
    required this.ch,
    required this.title,
    required this.body,
    required this.aud,
    required this.from,
    required this.at,
    required this.sendAt,
    required this.sentAt,
    required this.targets,
    required this.rec,
  });

  factory Noti.fromJson(Map<String, dynamic> j) {
    final rec = <String, String>{};
    final rawRec = j['rec'];
    if (rawRec is Map) {
      rawRec.forEach((k, v) => rec[k.toString()] = v.toString());
    }
    final rawTargets = j['targets'];
    return Noti(
      id: (j['id'] ?? '').toString(),
      ch: (j['ch'] ?? 'Push').toString(),
      title: (j['title'] ?? '').toString(),
      body: (j['body'] ?? '').toString(),
      aud: (j['aud'] ?? '').toString(),
      from: (j['from'] ?? '').toString(),
      at: (j['at'] as num?)?.toInt() ?? 0,
      sendAt: (j['sendAt'] as num?)?.toInt() ?? 0,
      sentAt: (j['sentAt'] as num?)?.toInt(),
      targets: rawTargets is List ? rawTargets.map((e) => e.toString()).toList() : <String>[],
      rec: rec,
    );
  }

  /// Thời điểm hiển thị: lúc phát, hoặc lúc tạo nếu chưa phát.
  int get shownAt => sentAt ?? at;
}

/// Số liệu giao tin của một thông báo.
class NotiStatus {
  final int got;
  final int skip;
  final int pend;
  final int total;
  final SendState state;
  const NotiStatus(this.got, this.skip, this.pend, this.total, this.state);
}

const ackWaitMs = 10000;

NotiStatus statusOf(Noti n) {
  var got = 0, skip = 0, pend = 0;
  for (final id in n.targets) {
    final r = n.rec[id];
    if (r == 'got') {
      got++;
    } else if (r == 'skip') {
      skip++;
    } else {
      pend++;
    }
  }
  final SendState st;
  if (n.sentAt == null) {
    st = SendState.queue;
  } else if (pend > 0 && DateTime.now().millisecondsSinceEpoch - n.sentAt! > ackWaitMs) {
    st = SendState.failed;
  } else {
    st = SendState.sent;
  }
  return NotiStatus(got, skip, pend, n.targets.length, st);
}

class Device {
  final String id;
  final String name;
  final String group;
  const Device(this.id, this.name, this.group);

  factory Device.fromJson(Map<String, dynamic> j) =>
      Device((j['id'] ?? '').toString(), (j['name'] ?? 'Thiết bị').toString(), (j['group'] ?? '').toString());
}
