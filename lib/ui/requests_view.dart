import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/errors.dart';
import '../core/home_widgets.dart';
import '../core/server.dart';
import '../core/tour.dart';
import '../studio/studio.dart';
import 'logo_photos.dart';
import 'ribbon.dart';
import 'skeleton.dart';
import 'studio_actions.dart';
import 'studio_dialogs.dart';
import 'theme.dart';

typedef Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

DateTime _at(Object? t) => t is Timestamp ? t.toDate() : DateTime.now(); // pending = just now
String day(Object? t) {
  final d = _at(t);
  return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final ink = Theme.of(context).colorScheme.onSurface;
    // One colour per kind of work: amber = the client's turn, blue = in the studio,
    // solid green = ready to hand over, soft green = handed over (money still due), grey = closed.
    final primary = Theme.of(context).colorScheme.primary;
    final (bg, fg) = switch (status) {
      'waiting' => (s.warnSoft, s.warnInk),
      'approved' || 'printing' => (s.accentSoft, primary),
      'ready' => (s.ok, s.onOk),
      'delivered' => (s.okSoft, s.okInk),
      'declined' => (s.sunk, Theme.of(context).colorScheme.error),
      'draft' => (s.sunk, ink),
      _ => (s.sunk, s.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(statusLabels[status] ?? status,
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w500)),
    );
  }
}

/// "12.11 · מחר": red once passed, amber from the Pi's first reminder on (the printing
/// still ahead + 2 days). Nothing without a deadline
/// or once delivered.
class DeadlineChip extends StatelessWidget {
  const DeadlineChip(this.r, {super.key});
  final Map<String, dynamic> r;

  @override
  Widget build(BuildContext context) {
    final n = daysLeft(r, DateTime.now());
    if (n == null) return const SizedBox.shrink();
    final s = context.studio;
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = n < 0 ? (scheme.errorContainer, scheme.onErrorContainer) : n <= remindDays(r) ? (s.warnSoft, s.warnInk) : (s.sunk, s.muted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.event_outlined, size: 14, color: fg),
        const SizedBox(width: 4),
        Text('${isoDay(r['deadline'])} · ${daysLeftText(n)}', style: TextStyle(color: fg, fontSize: 12)),
      ]),
    );
  }
}

/// A picture that won't load: the customer's initials, not an empty-picture icon.
class _Initials extends StatelessWidget {
  const _Initials(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Center(
        child: Text(initials(name),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Theme.of(context).colorScheme.primary)),
      );
}

/// The home tab: the list beside the open request on a wide screen, the list
/// alone on a phone (a request opens as its own page there).
class RequestsView extends StatefulWidget {
  const RequestsView({super.key});

  @override
  State<RequestsView> createState() => _RequestsViewState();
}

class _RequestsViewState extends State<RequestsView> {
  String? _open;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final list = RequestList(
          selected: wide ? _open : null,
          onOpen: (id) {
            if (wide) {
              setState(() => _open = id);
            } else {
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RequestPage(requestId: id)));
            }
          },
        );
        if (!wide) return list;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: (box.maxWidth * 0.42).clamp(380, 560), child: list),
          VerticalDivider(width: 1, color: context.studio.line),
          Expanded(
            child: _open == null
                ? TodayPanel(onOpen: (id) => setState(() => _open = id))
                : RequestDetail(key: ValueKey(_open), requestId: _open!),
          ),
        ]);
      });
}

/// With no request open on a wide screen: what is waiting for Alex, each line opens its request.
class TodayPanel extends StatefulWidget {
  const TodayPanel({super.key, required this.onOpen});
  final void Function(String id) onOpen;

  @override
  State<TodayPanel> createState() => _TodayPanelState();
}

class _TodayPanelState extends State<TodayPanel> {
  final _requests = requestsRef.orderBy('updatedAt', descending: true).snapshots();

  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _requests,
        builder: (context, snap) {
          if (!snap.hasData) return const SkeletonList();
          return TodayList([for (final d in snap.data!.docs) (d.id, d.data())], onOpen: widget.onOpen);
        },
      );
}

/// [TodayPanel]'s content, from plain rows (id, request).
class TodayList extends StatelessWidget {
  const TodayList(this.rows, {super.key, required this.onOpen});
  final List<(String, Map<String, dynamic>)> rows;
  final void Function(String id) onOpen;
  static const _looks = {
    'reply': (Icons.mark_chat_unread_outlined, 'הערות חדשות מלקוחות', 'לקרוא ולענות'),
    'soon': (Icons.event_outlined, 'תאריכי יעד בשבוע הקרוב', 'כולל כאלה שעברו'),
    'print': (Icons.print_outlined, 'להדפסה', 'אושרו או בהדפסה'),
    'ready': (Icons.local_shipping_outlined, 'מוכנות למסירה', 'להודיע ללקוח ולמסור'),
    'owed': (Icons.payments_outlined, 'נמסרו, ממתינות לתשלום', 'לשלוח דרישת תשלום או לרשום תשלום'),
    'draft': (Icons.edit_note_outlined, 'טיוטות', 'לסיים ולפרסם ללקוח'),
    'client': (Icons.hourglass_empty, 'אצל הלקוח', 'מחכות לאישור שלו'),
  };

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final groups = todayGroups(rows, DateTime.now());
    final byId = {for (final (id, r) in rows) id: r};
    Widget line(String id) {
      final r = byId[id]!;
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${r['customerName'] ?? ''}', style: TextStyle(color: s.muted)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (r['deadline'] != null) ...[DeadlineChip(r), const SizedBox(width: 6)],
          StatusChip('${r['status']}'),
        ]),
        onTap: () => onOpen(id),
      );
    }

    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('מה מחכה לך', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 4),
      Text(groups.isEmpty ? 'אין כרגע שום דבר שמחכה לך. בוחרים בקשה מהרשימה, או "בקשה חדשה" למעלה.'
          : 'לחיצה על שורה פותחת את הבקשה.', style: TextStyle(color: s.muted)),
      const SizedBox(height: 16),
      Wrap(spacing: 16, runSpacing: 16, children: [
        for (final (key, ids) in groups)
          SizedBox(
            width: 360,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(_looks[key]!.$1, size: 20, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_looks[key]!.$2, style: const TextStyle(fontWeight: FontWeight.w700))),
                    Text('${ids.length}', style: TextStyle(color: s.muted, fontWeight: FontWeight.w700)),
                  ]),
                  Text(_looks[key]!.$3, style: TextStyle(color: s.muted, fontSize: 12)),
                  for (final id in ids.take(5)) line(id),
                  if (ids.length > 5) Text('ועוד ${ids.length - 5}', style: TextStyle(color: s.muted, fontSize: 12)),
                ]),
              ),
            ),
          ),
      ]),
    ]);
  }
}

/// On a phone: one request, with the ribbon's actions under its title.
class RequestPage extends StatelessWidget {
  const RequestPage({super.key, required this.requestId});
  final String requestId;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('בקשה')),
        body: RequestDetail(requestId: requestId),
      );
}

class RequestList extends StatefulWidget {
  const RequestList({super.key, required this.selected, required this.onOpen});
  final String? selected;
  final void Function(String id) onOpen;

  @override
  State<RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<RequestList> {
  final _requests = requestsRef.orderBy('updatedAt', descending: true).snapshots();
  final _customers = customersRef.snapshots();
  String? _filter = 'active'; // 'active' (not paid or cancelled), a status, 'reply', or null for all
  String _query = '', _sort = 'updated';
  static const _sorts = {'updated': 'עודכן לאחרונה', 'created': 'נפתח לאחרונה', 'customer': 'לפי לקוח'};

  Future<void> _menu(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('שינוי שם'), onTap: () => Navigator.pop(c, 'rename')),
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('מחיקה'), onTap: () => Navigator.pop(c, 'delete')),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (choice == 'rename') {
      final c = TextEditingController(text: '${d['title']}');
      final title = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('שם הבקשה'),
          content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ביטול')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('שמירה')),
          ],
        ),
      );
      if (title != null && title.trim().isNotEmpty) {
        edit('שינוי שם', d, {'title': title.trim()}).catchError((Object e) => showError(messenger, e, 'השמירה נכשלה'));
      }
    } else if (choice == 'delete') {
      // Not undoable: the versions, files, quotes and comments go too, so ask.
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('למחוק את "${d['title']}"?'),
          content: Text(d['status'] == 'draft'
              ? 'הבקשה עוד לא פורסמה ללקוח. הגרסאות והקבצים שלה יימחקו. אי אפשר לבטל.'
              : 'הלקוח כבר ראה אותה. יימחקו גם הגרסאות, הקבצים, הצעות המחיר וההערות, והיא תיעלם מהקישור של הלקוח. אי אפשר לבטל.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ביטול')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('מחיקה')),
          ],
        ),
      );
      if (yes == true) deleteRequest(d.id).catchError((Object e) => showError(messenger, e, 'המחיקה נכשלה'));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _customers,
        builder: (context, cs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _requests,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                  child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(errorText(snap.error!, 'טעינת הבקשות נכשלה'), textAlign: TextAlign.center),
              ));
            }
            if (!snap.hasData) return const SkeletonList();
            final all = snap.data!.docs;
            final tokens = {for (final c in cs.data?.docs ?? const <Doc>[]) c.id: '${c.data()?['portalToken'] ?? ''}'};
            final waiting = all.where((d) => d['status'] == 'waiting');
            updateHomeWidgets(open: waiting.length, titles: [for (final d in waiting.take(3)) '${d['title']}']);
            final q = _query.trim().toLowerCase();
            final shown = all
                .where((d) => switch (_filter) {
                      null => true,
                      'active' => isActive('${d['status']}'),
                      'reply' => d.data()['needsReply'] == true,
                      final f => d['status'] == f,
                    })
                .where((d) => q.isEmpty || '${d['title']} ${d.data()['customerName'] ?? ''}'.toLowerCase().contains(q))
                .toList();
            // The stream comes newest-updated first; the other orders sort here.
            if (_sort == 'created') shown.sort((a, b) => _at(b.data()['createdAt']).compareTo(_at(a.data()['createdAt'])));
            if (_sort == 'customer') {
              shown.sort((a, b) => '${a.data()['customerName'] ?? ''}'.compareTo('${b.data()['customerName'] ?? ''}'));
            }
            final counts = <String?, int>{
              null: all.length,
              'active': all.where((d) => isActive('${d['status']}')).length,
              'reply': all.where((d) => d.data()['needsReply'] == true).length,
              for (final s in statuses) s: all.where((d) => d['status'] == s).length,
            };
            final chips = [
              for (final f in <String?>['active', 'reply', ...statuses, null])
                if (f == null || f == 'active' || counts[f]! > 0)
                  ChoiceChip(
                    label: Text('${switch (f) { null => 'הכול', 'active' => 'פעילות', 'reply' => 'הערות חדשות', _ => statusLabels[f] }} ${counts[f]}'),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
            ];
            Widget row(QueryDocumentSnapshot<Map<String, dynamic>> d) => _RequestRow(
                  d,
                  token: tokens[d['customerId']] ?? '',
                  selected: widget.selected == d.id,
                  onTap: () => widget.onOpen(d.id),
                  onMenu: () => _menu(d),
                );
            return RefreshIndicator(
              onRefresh: () => requestsRef
                  .get(const GetOptions(source: Source.server))
                  .timeout(const Duration(seconds: 10))
                  .then((_) {}, onError: (_) {}),
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search), hintText: 'חיפוש לפי שם בקשה או לקוח', isDense: true),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'מיון: ${_sorts[_sort]}',
                        icon: const Icon(Icons.sort),
                        initialValue: _sort,
                        onSelected: (v) => setState(() => _sort = v),
                        itemBuilder: (_) => [for (final e in _sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                  ),
                  if (all.isNotEmpty && shown.isEmpty)
                    Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(_filter == 'active' && q.isEmpty ? 'אין הזמנות פעילות. הכול נמסר ושולם.' : 'אין בקשות שמתאימות לחיפוש.',
                            textAlign: TextAlign.center)),
                  if (all.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('עוד אין בקשות. מתחילים ב"לקוח חדש" ואז "בקשה חדשה" ברצועה למעלה.',
                          textAlign: TextAlign.center),
                    ),
                  for (final (i, d) in shown.indexed)
                    if (i == 0) TourTarget('home.first', child: row(d)) else row(d),
                ],
              ),
            );
          },
        ),
      );
}

class _RequestRow extends StatelessWidget {
  const _RequestRow(this.d, {required this.token, required this.selected, required this.onTap, required this.onMenu});
  final QueryDocumentSnapshot<Map<String, dynamic>> d;
  final String token;
  final bool selected;
  final VoidCallback onTap, onMenu;

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final r = d.data();
    final shown = r['publishedVersionId'] as String?;
    final versions = (r['latestVersion'] as num?)?.toInt() ?? 0;
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      type: selected ? MaterialType.canvas : MaterialType.transparency,
      color: selected ? s.accentSoft : null,
      child: InkWell(
        onTap: onTap,
        onLongPress: onMenu,
        onSecondaryTap: onMenu,
        child: Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: s.line))),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            // Three looks: published (its picture), a design uploaded but not yet with the client
            // (filled blue with the version), and an empty request (outline only).
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                  color: shown != null ? s.sunk : versions > 0 ? s.accentSoft : null,
                  border: shown == null && versions == 0 ? Border.all(color: s.line, width: 1.5) : null,
                  borderRadius: BorderRadius.circular(8)),
              clipBehavior: Clip.antiAlias,
              child: shown != null && token.isNotEmpty && hasServer
                  ? Image.network(fileUrl(token, shown, 'preview.png'),
                      fit: BoxFit.contain, errorBuilder: (_, _, _) => _Initials('${r['customerName'] ?? r['title']}'))
                  : versions > 0
                      ? Stack(alignment: Alignment.center, children: [
                          Icon(Icons.view_in_ar, color: primary, semanticLabel: 'יש עיצוב, טרם נשלח ללקוח'),
                          Positioned(
                            bottom: 2,
                            left: 3,
                            child: Text('v$versions', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: primary)),
                          ),
                        ])
                      : Icon(Icons.add_photo_alternate_outlined, color: s.line, semanticLabel: 'אין עיצוב עדיין'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ),
                  if (r['needsReply'] == true) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.mark_chat_unread_outlined, size: 18, color: Theme.of(context).colorScheme.primary,
                        semanticLabel: 'הערה חדשה מהלקוח'),
                  ],
                ]),
                Text(
                    '${r['customerName'] ?? ''} · ${versions == 0 ? 'אין עיצוב' : 'גרסה $versions${shown == null ? ' · טרם נשלח ללקוח' : ''}'} · ${r['qty'] ?? 1} יח׳ · ${day(r['updatedAt'])}',
                    style: TextStyle(fontSize: 12, color: s.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              StatusChip('${r['status']}'),
              if (r['deadline'] != null) ...[const SizedBox(height: 4), DeadlineChip(r)],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// One request: the design on screen (2D, with the customer's pins), its
/// versions, the price and the conversation.
class RequestDetail extends StatefulWidget {
  const RequestDetail({super.key, required this.requestId});
  final String requestId;

  @override
  State<RequestDetail> createState() => _RequestDetailState();
}

class _RequestDetailState extends State<RequestDetail> {
  late final _request = requestsRef.doc(widget.requestId).snapshots();
  late final _versions = versionsRef.where('requestId', isEqualTo: widget.requestId).snapshots();
  late final _quotes = quotesRef.where('requestId', isEqualTo: widget.requestId).snapshots();
  late final _comments = commentsRef.where('requestId', isEqualTo: widget.requestId).snapshots();
  late final _payments = paymentsRef.where('requestId', isEqualTo: widget.requestId).snapshots();
  Stream<Doc>? _customer;
  String? _versionId;
  String _view = '2d';
  int _frame = -1, _focus = 0; // _frame -1: the version's first tile; _focus: bumped to re-open the preview on a comment's pin
  bool _seen = false;
  final _reply = TextEditingController();

  @override
  void dispose() {
    if (selection.value?.request.id == widget.requestId) {
      // After this frame: the ribbon may be building right now.
      scheduleMicrotask(() => selection.value = null);
    }
    _reply.dispose();
    super.dispose();
  }

  Widget _fail(Object e) => Center(
      child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(e, 'טעינת הבקשה נכשלה'), textAlign: TextAlign.center)));

  @override
  Widget build(BuildContext context) => StreamBuilder<Doc>(
        stream: _request,
        builder: (context, rs) {
          if (rs.hasError) return _fail(rs.error!);
          if (!rs.hasData) return const SkeletonList();
          final request = rs.data!;
          if (!request.exists) return const Center(child: Text('הבקשה נמחקה.'));
          _customer ??= customersRef.doc('${request['customerId']}').snapshots();
          return StreamBuilder<Doc>(
            stream: _customer,
            builder: (context, cs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _versions,
              builder: (context, vs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _quotes,
                builder: (context, qs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _comments,
                  builder: (context, ms) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _payments,
                    builder: (context, ps) {
                      final err = vs.error ?? qs.error ?? ms.error ?? ps.error;
                      if (err != null) return _fail(err);
                      if (!vs.hasData || !qs.hasData || !ms.hasData || !ps.hasData) return const SkeletonList();
                      return _body(request, cs.data, vs.data!.docs, qs.data!.docs, ms.data!.docs, ps.data!.docs);
                    },
                  ),
                ),
              ),
            ),
          );
        },
      );

  Widget _body(Doc request, Doc? customer, Docs versionDocs, Docs quoteDocs, Docs commentDocs, Docs paymentDocs) {
    final r = request.data()!;
    final versions = [...versionDocs]..sort((a, b) => (a['n'] as int).compareTo(b['n'] as int));
    final quotes = [...quoteDocs]..sort((a, b) => _at(a['createdAt']).compareTo(_at(b['createdAt'])));
    final comments = [...commentDocs]..sort((a, b) => _at(a['createdAt']).compareTo(_at(b['createdAt'])));
    final version = versions.where((v) => v.id == _versionId).firstOrNull ??
        versions.where((v) => v.id == r['publishedVersionId']).firstOrNull ??
        versions.lastOrNull;
    final sel = Selection(request: request, customer: customer, versions: versions, version: version);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      selection.value = sel;
      if (r['needsReply'] == true && !_seen) {
        _seen = true; // opened = read
        request.reference.update({'needsReply': false}).ignore();
      }
    });

    final s = context.studio;
    final pinned = {for (final (i, c) in comments.where((c) => c['pin'] != null).indexed) c.id: i + 1};
    final token = '${customer?.data()?['portalToken'] ?? ''}';
    final open = r['status'] == 'draft' || r['status'] == 'waiting';
    final quote = quotes.where((q) => q.id == r['quoteId']).firstOrNull;
    final views = [
      for (final (k, f, label) in const [
        ('2d', 'preview.png', '2D'),
        ('3d', 'spin.jpg', 'תלת-ממד'),
        ('asm', 'spin_asm.jpg', 'על המיקרופון'),
        ('names', 'names.jpg', 'בדיקת שמות'),
      ])
        if (version != null && filesOf(version).contains(f)) (k, f, label),
    ];
    final view = views.where((v) => v.$1 == _view).firstOrNull ?? views.firstOrNull;
    final sheet = view != null && view.$2.startsWith('spin') ? spinSheetOf(version?.data()) : (1, 1, 1, 0);
    final openComments = comments.where((c) => c['from'] == 'client' && c.data()['done'] != true).length;
    // A pinned comment opens its version, view and turn in the preview.
    void show(QueryDocumentSnapshot<Map<String, dynamic>> c) {
      final pin = c['pin'] as Map?;
      if (pin == null) return;
      setState(() {
        _versionId = '${c['versionId']}';
        _view = '${pin['view']}';
        _frame = ((pin['z'] as num?) ?? 0).round();
        _focus++;
      });
    }

    final payments = [...paymentDocs]..sort((a, b) => _at(a['at']).compareTo(_at(b['at'])));
    final paid = payments.fold(0, (a, p) => a + (p['amount'] as int));

    // Reopening an approved request: the client approves again (the approval stays in the history).
    Future<void> reopen() async {
      final messenger = ScaffoldMessenger.of(context);
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('לפתוח מחדש?'),
          content: const Text('הבקשה תחזור ל"ממתין לאישור" והלקוח יאשר שוב (אותה גרסה ומחיר, או חדשים שתפרסם). '
              'האישור הקודם נשמר בהיסטוריה. כדאי לשלוח ללקוח הודעה.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ביטול')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('פתח מחדש')),
          ],
        ),
      );
      if (yes == true) await reopenRequest(request.id).catchError((Object e) => showError(messenger, e, 'הפתיחה מחדש נכשלה'));
    }

    void change(String st) {
            // Back before approval from an approved request: that is reopening it (server: approval to history).
            if (r['approvedAt'] != null && (st == 'draft' || st == 'waiting')) {
              reopen();
              return;
            }
            // שולם with money still owed: ask how it was paid and log it, so the balance follows.
            final due = st == 'paid' && quote != null ? leftToPay(quoteMoney(quote.data()).total, paid) : 0;
            if (due > 0) {
              showDialog<void>(context: context, builder: (_) => PaymentDialog(request: request, left: due, markPaid: true));
              return;
            }
            final messenger = ScaffoldMessenger.of(context);
            setStatus(request, st).then((_) {
              // C-8: offer the client's "ready" message; nothing is sent by itself.
              if (st == 'ready' && customer != null && mounted) {
                messenger.showSnackBar(SnackBar(
                  persist: false,
                  duration: const Duration(seconds: 8),
                  content: const Text('הבקשה מוכנה'),
                  action: SnackBarAction(label: 'הודעה ללקוח', onPressed: () => sendReady(context, sel)),
                ));
              }
            }, onError: (Object e) {
              if (mounted) showError(messenger, e, 'שינוי הסטטוס נכשל');
            });
    }

    // The one thing to do next, as the big button (the rest stay in the row above and in the cards).
    final pub = publishable(sel);
    final (IconData, String, VoidCallback)? next = switch ('${r['status']}') {
      'draft' when pub != null => (Icons.send_outlined, 'פרסם ללקוח (v${pub['n']})', () => publishVersion(context, sel)),
      'waiting' when customer != null => (Icons.chat_outlined, 'תזכורת ללקוח בוואטסאפ', () => sendWhatsapp(context, customer)),
      'approved' => (Icons.print_outlined, 'התחלת הדפסה', () => change('printing')),
      'printing' => (Icons.check_circle_outline, 'מוכן', () => change('ready')),
      'ready' => (Icons.local_shipping_outlined, 'נמסר ללקוח', () => change('delivered')),
      'delivered' => (Icons.payments_outlined, 'שולם', () => change('paid')),
      _ => null,
    };

    final header = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${r['title']}', style: Theme.of(context).textTheme.titleLarge)),
        PopupMenuButton<String>(
          tooltip: 'שינוי סטטוס',
          onSelected: change,
          itemBuilder: (_) => [for (final st in statuses) PopupMenuItem(value: st, child: Text(statusLabels[st]!))],
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            StatusChip('${r['status']}'),
            Icon(Icons.arrow_drop_down, color: s.muted),
          ]),
        ),
      ]),
      Text('${r['customerName'] ?? ''} · ${r['qty'] ?? 1} יחידות${micKinds[r['mic']] == null ? '' : ' · מיקרופון ${micKinds[r['mic']]}'}', style: TextStyle(color: s.muted)),
      const SizedBox(height: 12),
      StatusSteps('${r['status']}', onTap: change),
      if (next != null) ...[
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: next.$3, icon: Icon(next.$1), label: Text(next.$2)),
      ],
      const SizedBox(height: 8),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        // C-8: by hand or by B5 (Gift Factory / Flag Maker), a ready request offers the client's message.
        if (r['status'] == 'ready' && customer != null)
          FilledButton.tonalIcon(
            onPressed: () => sendReady(context, sel),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('הודעת "מוכן" ללקוח'),
          ),
        TextButton.icon(
          onPressed: () => pickDeadline(context, request),
          icon: const Icon(Icons.event_outlined),
          label: Text(deadlineOf(r) == null ? 'הוספת תאריך יעד' : 'תאריך יעד: ${isoDay(r['deadline'])}.${deadlineOf(r)!.year}'),
        ),
        if (r['deadline'] != null) ...[
          DeadlineChip(r),
          IconButton(
            tooltip: 'הסרת תאריך היעד',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              final messenger = ScaffoldMessenger.of(context);
              setDeadline(request, null).catchError((Object e) => showError(messenger, e, 'השמירה נכשלה'));
            },
          ),
        ],
      ]),
      TextButton.icon(
        onPressed: () => pickGift(context, request),
        icon: const Icon(Icons.redeem_outlined),
        label: Text(r['gift'] == null ? 'מוצר מהאתר (לא חובה)' : 'מוצר: ${r['gift']}'),
      ),
      if ('${r['notes'] ?? ''}'.isNotEmpty) Text('הערות: ${r['notes']}', style: TextStyle(color: s.muted)),
      TextButton.icon(
        onPressed: () => editNotes(context, request),
        icon: const Icon(Icons.edit_note_outlined),
        label: Text('${r['notes'] ?? ''}'.isEmpty ? 'הוספת הערה' : 'עריכת הערות'),
      ),
    ]);

    final preview = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (versions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text('עוד אין גרסה. מייצאים מה-Flag Maker (Send to CRM), או "ייבוא גרסה" ברצועה.',
                  textAlign: TextAlign.center, style: TextStyle(color: s.muted)),
            )
          else ...[
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final v in versions)
                ChoiceChip(
                  label: Text('v${v['n']}${switch (v['state']) {
                    'draft' => ' · טיוטה',
                    'approved' => ' · אושרה',
                    _ when r['status'] == 'waiting' && offeredVersions(r).length > 1 =>
                      offeredVersions(r).contains(v.id) ? ' · לבחירת הלקוח' : '',
                    _ => v.id == r['publishedVersionId'] ? ' · אצל הלקוח' : '',
                  }}'),
                  selected: v.id == version?.id,
                  onSelected: (_) => setState(() => _versionId = v.id),
                ),
            ]),
            const SizedBox(height: 12),
            if (view != null && token.isNotEmpty && hasServer) ...[
              if (views.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [for (final (k, _, label) in views) ButtonSegment(value: k, label: Text(label))],
                    selected: {view.$1},
                    onSelectionChanged: (k) => setState(() {
                      _view = k.first;
                      _frame = -1;
                    }),
                  ),
                ),
              // Gift Factory's name check is one tall picture, read by scrolling: no turning, no pins.
              if (view.$1 == 'names')
                SizedBox(
                  height: 480,
                  child: SingleChildScrollView(
                    child: Image.network(fileUrl(token, version!.id, view.$2),
                        width: double.infinity,
                        fit: BoxFit.fitWidth,
                        errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: s.muted)),
                  ),
                )
              else
                SizedBox(
                  height: 320,
                  child: PinnedPreview(
                    key: ValueKey('${version!.id}/${view.$1}/$_focus'),
                    url: fileUrl(token, version.id, view.$2),
                    cols: sheet.$1,
                    rows: sheet.$2,
                    turns: sheet.$3,
                    frame: _frame < 0 ? sheet.$4 : _frame,
                    pins: [
                      // shortcut: the app shows a version's first plate tab only; the others are in "תצוגת לקוח".
                      for (final c in comments)
                        if (c['versionId'] == version.id &&
                            (c['pin'] as Map?)?['view'] == view.$1 &&
                            (((c['pin'] as Map)['tab'] as num?) ?? 0) == 0)
                          (Offset(((c['pin'] as Map)['x'] as num).toDouble(), ((c['pin'] as Map)['y'] as num).toDouble()),
                              '${pinned[c.id]}', (((c['pin'] as Map)['z'] as num?) ?? 0).round()),
                    ],
                  ),
                ),
              if (view.$2.startsWith('spin'))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('גוררים ימינה ושמאלה לסיבוב', style: TextStyle(fontSize: 12, color: s.muted)),
                ),
            ],
            if (version != null && '${version['note'] ?? ''}'.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text('${version['note']}', style: TextStyle(color: s.muted))),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: () => previewInBrowser(context, sel),
                icon: const Icon(Icons.view_in_ar_outlined),
                label: const Text('תצוגת לקוח (3D)'),
              ),
              if (publishable(sel) != null)
                FilledButton.icon(
                  onPressed: () => publishVersion(context, sel),
                  icon: const Icon(Icons.send_outlined),
                  label: Text('פרסם ללקוח (v${publishable(sel)!['n']})'),
                ),
            ]),
          ],
        ]),
      ),
    );

    final money_ = quote == null ? null : quoteMoney(quote.data());
    final discount = (quote?.data()['discount'] as int?) ?? 0;
    final quoteCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('הצעת מחיר', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (quote == null)
            Text('עוד אין מחיר. הלקוח יכול לאשר רק עיצוב עם מחיר.', style: TextStyle(color: s.muted))
          else ...[
            MoneyLine('${quote['qty']} × ${ltr(shekel(quote['unit'] as int))}', (quote['unit'] as int) * (quote['qty'] as int)),
            if (discount > 0)
              MoneyLine(quote.data()['discountPct'] != null ? 'הנחה ${quote['discountPct']}%' : 'הנחה', -discount),
            if ((quote['vatPercent'] as int) > 0) MoneyLine('מע״מ ${quote['vatPercent']}%', money_!.vat),
            const Divider(),
            MoneyLine('סה״כ ללקוח', money_!.total, bold: true),
            Text('בפורטל הלקוח רואה רק את הסה״כ.', style: TextStyle(color: s.muted, fontSize: 12)),
            if ('${quote['note'] ?? ''}'.isNotEmpty) Text('${quote['note']}', style: TextStyle(color: s.muted)),
            for (final q in quotes.where((q) => q.id != quote.id))
              Text('קודם: ${ltr(shekel(quoteMoney(q.data()).total))} · ${day(q['createdAt'])}',
                  style: TextStyle(color: s.muted, fontSize: 12)),
          ],
          if (r['approvedAt'] != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: s.okSoft, borderRadius: BorderRadius.circular(10)),
              child: Text('הלקוח אישר את v${versions.where((v) => v.id == r['approvedVersionId']).firstOrNull?['n'] ?? ''} '
                  'ואת המחיר ב-${day(r['approvedAt'])}', style: TextStyle(color: s.okInk, fontWeight: FontWeight.w500)),
            ),
          if (r['approvedAt'] != null && const {'approved', 'printing', 'ready', 'delivered'}.contains(r['status']))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: reopen, icon: const Icon(Icons.lock_open_outlined, size: 18), label: const Text('פתח מחדש')),
            ),
          for (final a in (r['approvals'] as List? ?? const []).whereType<Map>())
            Text('אושר קודם: v${versions.where((v) => v.id == a['versionId']).firstOrNull?['n'] ?? ''} ב-${day(a['at'])}'
                ' · נפתח מחדש ב-${day(a['reopenedAt'])}', style: TextStyle(color: s.muted, fontSize: 12)),
          if (open) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => QuoteDialog(
                      request: request, current: quote?.data(), suggestion: productionOf(r)['quote'] as Map?)),
              child: Text(quote == null ? 'הוספת מחיר' : 'מחיר חדש'),
            ),
          ],
        ]),
      ),
    );

    final owed = money_ != null && owes('${r['status']}');
    final left = owed ? leftToPay(money_.total, paid) : 0;
    final payCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('תשלומים', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('הלקוח רואה רק כמה נותר לתשלום, לא את הרשימה.', style: TextStyle(color: s.muted, fontSize: 12)),
          const SizedBox(height: 8),
          for (final p in payments) _Payment(p),
          if (payments.isNotEmpty) MoneyLine('שולם', paid),
          if (owed) ...[
            const Divider(),
            MoneyLine(left == 0 ? 'שולם במלואו' : 'נותר לתשלום', left, bold: true),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (_) => PaymentDialog(request: request, left: left)),
            icon: const Icon(Icons.payments_outlined),
            label: const Text('רישום תשלום'),
          ),
        ]),
      ),
    );

    // What Gift Factory reported, and the client's guest list (both written by the server).
    final production = productionOf(r);
    final gfQuote = production['quote'] as Map?;
    final progress = production['progress'] as Map?;
    final actual = production['actualCost'] as Map?;
    final guests = r['guests'] as Map?;
    final printer = r['printer'] as Map?;
    final approvedQuote = quotes.where((q) => q.id == (r['approvedQuoteId'] ?? r['quoteId'])).firstOrNull;
    final earned = profit(r, approvedQuote?.data());
    final small = TextStyle(color: s.muted, fontSize: 12);
    final productionCard = gfQuote == null && progress == null && actual == null && guests == null && printer == null
        ? null
        : Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('ייצור · Gift Factory', style: Theme.of(context).textTheme.titleMedium),
                if (guests != null)
                  Row(children: [
                    Expanded(
                      child: Text(
                          'רשימת אורחים מהלקוח: ${guests['names']} שמות, ${guests['gifts']} מתנות · ${day(guests['uploadedAt'])}'),
                    ),
                    TextButton.icon(
                      onPressed: () => downloadGuests(context, sel),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('הורדה'),
                    ),
                  ]),
                if (gfQuote != null) ...[
                  const SizedBox(height: 8),
                  const Text('הצעה מ-Gift Factory', style: TextStyle(fontWeight: FontWeight.w500)),
                  Text(
                      '${gfQuote['units']} יח׳ · ${gfQuote['plates']} פלטות · ${gfQuote['printHours']} שעות הדפסה'
                      '${gfQuote['finishDate'] == null ? '' : ' · מוכן עד ${isoDay(gfQuote['finishDate'])}'}',
                      style: small),
                  MoneyLine('עלות ליחידה', gfQuote['unitCost'] as int),
                  MoneyLine('מחיר מוצע ליחידה', gfQuote['unitPrice'] as int),
                  MoneyLine('סה״כ לפני מע״מ', gfQuote['total'] as int, bold: true),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('פירוט העלות ליחידה', style: small),
                    children: [
                      for (final (k, label) in const [
                        ('filament', 'חומר'),
                        ('power', 'חשמל'),
                        ('wear', 'בלאי'),
                        ('packaging', 'אריזה'),
                        ('labour', 'עבודה'),
                      ])
                        MoneyLine(label, ((gfQuote['breakdown'] as Map?)?[k] as int?) ?? 0),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text('מרווח לכשלים: ${(gfQuote['breakdown'] as Map?)?['failureMarginPct'] ?? 0}%', style: small),
                      ),
                    ],
                  ),
                  if (open)
                    FilledButton.tonal(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => QuoteDialog(
                              request: request,
                              current: quote?.data(),
                              unit: gfQuote['unitPrice'] as int,
                              qty: gfQuote['units'] as int,
                              suggestion: gfQuote)),
                      child: const Text('שימוש כהצעת מחיר'),
                    ),
                ],
                if (progress != null) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: (progress['platesTotal'] as int) > 0
                        ? (progress['platesDone'] as int) / (progress['platesTotal'] as int)
                        : 0,
                    semanticsLabel: 'התקדמות ההדפסה',
                  ),
                  const SizedBox(height: 4),
                  Text(
                      'פלטה ${progress['platesDone']} מתוך ${progress['platesTotal']} · '
                      '${progress['unitsOk']} מתוך ${progress['unitsTarget']} יחידות תקינות'
                      '${(progress['failedUnits'] as int) > 0 ? ' · ${progress['failedUnits']} נכשלו' : ''}'
                      '${progress['finishDate'] == null ? '' : ' · מוכן עד ${isoDay(progress['finishDate'])}'}',
                      style: small),
                ],
                if (printer != null) ...[
                  const SizedBox(height: 8),
                  Text(
                      'מדפסת: פלטה ${printer['plate']} מתוך ${printer['plates']} · '
                      '${printerStates[printer['state']] ?? printer['state']}'
                      '${printer['state'] == 'printing' ? ' · עוד ${printer['minutesLeft']} דק׳' : ''}'
                      '${printer['at'] == null ? '' : ' · עודכן ${day(printer['at'])}'}',
                      style: small),
                ],
                if (actual != null) ...[
                  const SizedBox(height: 8),
                  MoneyLine('עלות בפועל', actual['total'] as int),
                  if (earned != null) MoneyLine('רווח (לפני מע״מ)', earned, bold: true),
                ],
              ]),
            ),
          );

    // B8: what the Flag Maker estimated for its newest version that says.
    final est = versions.reversed.map((v) => v.data()['estimate'] as Map?).nonNulls.firstOrNull;
    final estimateCard = est == null
        ? null
        : Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('הערכה מ-Flag Maker (ליחידה)', style: Theme.of(context).textTheme.titleMedium),
                Text(
                    [
                      if (est['printMinutes'] != null) '${est['printMinutes']} דק׳ הדפסה',
                      if (est['grams'] != null) '${est['grams']} גרם',
                    ].join(' · '),
                    style: small),
                if (est['costAgorot'] != null) MoneyLine('עלות ליחידה', est['costAgorot'] as int),
                if (est['suggestedAgorot'] != null) MoneyLine('מחיר מוצע ליחידה', est['suggestedAgorot'] as int, bold: true),
                if (open && est['suggestedAgorot'] != null)
                  FilledButton.tonal(
                    onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => QuoteDialog(
                            request: request,
                            current: quote?.data(),
                            unit: est['suggestedAgorot'] as int,
                            suggestion: {
                              'from': 'Flag Maker',
                              'unitPrice': est['suggestedAgorot'],
                              if (est['costAgorot'] != null) 'unitCost': est['costAgorot'],
                            })),
                    child: const Text('שימוש כהצעת מחיר'),
                  ),
              ]),
            ),
          );

    Future<void> send() async {
      final text = _reply.text.trim();
      if (text.isEmpty || version == null) return;
      _reply.clear();
      try {
        await reply(request, version, text);
      } catch (e) {
        if (mounted) showError(ScaffoldMessenger.of(context), e, 'התשובה לא נשלחה');
      }
    }

    final talk = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(openComments == 0 ? 'הערות' : 'הערות · $openComments פתוחות', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (comments.isEmpty) Text('עוד אין הערות.', style: TextStyle(color: s.muted)),
          for (final c in comments) _Comment(c, pin: pinned[c.id], onShow: () => show(c)),
          if (version != null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _reply,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => send(),
              decoration: InputDecoration(
                hintText: 'תשובה ללקוח (על v${version['n']})…',
                suffixIcon: IconButton(tooltip: 'שליחה', icon: const Icon(Icons.send), onPressed: send),
              ),
            ),
          ],
        ]),
      ),
    );

    return Column(children: [
      const Ribbon(compact: true),
      Expanded(child: LayoutBuilder(
      builder: (context, box) => ListView(padding: const EdgeInsets.all(16), children: [
        header,
        const SizedBox(height: 16),
        preview,
        const SizedBox(height: 16),
        if ((r['artwork'] as Map?)?.isNotEmpty ?? false) ...[
          _Artwork(requestId: request.id, artwork: (r['artwork'] as Map).cast<String, dynamic>()),
          const SizedBox(height: 16),
        ],
        // The printed product as it came out (camera, gallery / Google Photos, or a file on the PC); studio only.
        if (const {'printing', 'ready', 'delivered', 'paid'}.contains(r['status'])) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: LogoPhotos(key: ValueKey('p${request.id}'), base: productPhotosOf(request.id), title: 'תמונות המוצר'),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (productionCard != null) ...[productionCard, const SizedBox(height: 16)],
        if (estimateCard != null) ...[estimateCard, const SizedBox(height: 16)],
        if (box.maxWidth >= 700)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 320, child: Column(children: [quoteCard, const SizedBox(height: 16), payCard])),
            const SizedBox(width: 16),
            Expanded(child: talk),
          ])
        else ...[
          quoteCard,
          const SizedBox(height: 16),
          payCard,
          const SizedBox(height: 16),
          talk,
        ],
      ]),
    )),
    ]);
  }
}

/// Where the order is in the flow (in reading order, so right to left in Hebrew); tapping a step sets it.
class StatusSteps extends StatelessWidget {
  const StatusSteps(this.status, {super.key, required this.onTap});
  final String status;
  final void Function(String) onTap;

  static const _flow = ['draft', 'waiting', 'approved', 'printing', 'ready', 'delivered', 'paid'];

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final primary = Theme.of(context).colorScheme.primary;
    if (status == 'declined') return const StatusChip('declined');
    final at = _flow.indexOf(status);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final (i, st) in _flow.indexed) ...[
          if (i > 0) Container(width: 14, height: 2, color: i <= at ? primary : s.line),
          Semantics(
            button: true,
            selected: i == at,
            label: 'סטטוס ${statusLabels[st]}',
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: i == at ? null : () => onTap(st),
              child: i == at
                  ? StatusChip(st)
                  : Container(
                      constraints: const BoxConstraints(minHeight: 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (i < at) ...[Icon(Icons.check, size: 14, color: primary), const SizedBox(width: 2)],
                        Text(statusLabels[st]!, style: TextStyle(fontSize: 12, color: i < at ? primary : s.muted)),
                      ]),
                    ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// One payment received, with a delete for a mistake (payments are never edited).
class _Payment extends StatelessWidget {
  const _Payment(this.p);
  final QueryDocumentSnapshot<Map<String, dynamic>> p;

  @override
  Widget build(BuildContext context) {
    final note = '${p.data()['note'] ?? ''}';
    return Row(children: [
      Expanded(
        child: MoneyLine('${day(p['at'])} · ${paymentMethods[p['method']] ?? p['method']}${note.isEmpty ? '' : ' · $note'}',
            p['amount'] as int),
      ),
      IconButton(
        tooltip: 'מחיקת התשלום',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.close, size: 18),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final yes = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('למחוק תשלום של ${ltr(shekel(p['amount'] as int))}?'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ביטול')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('מחיקה')),
              ],
            ),
          );
          if (yes == true) deleteUndoable('מחיקת תשלום', p).catchError((Object e) => showError(messenger, e, 'המחיקה נכשלה'));
        },
      ),
    ]);
  }
}

class _Comment extends StatelessWidget {
  const _Comment(this.c, {this.pin, required this.onShow});
  final QueryDocumentSnapshot<Map<String, dynamic>> c;
  final int? pin;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final scheme = Theme.of(context).colorScheme;
    final mine = c['from'] == 'studio';
    final view = (c['pin'] as Map?)?['view'];
    final done = c.data()['done'] == true;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: mine ? s.accentSoft : s.sunk, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          '${mine ? 'את/ה' : 'הלקוח'} · v${c['versionN'] ?? ''} · ${day(c['createdAt'])}'
          '${view == '2d' ? ' · נעוץ בתמונה' : view == '3d' ? ' · נעוץ בתלת-ממד' : view == 'asm' ? ' · נעוץ על המיקרופון' : ''}'
          '${done ? ' · ✓ טופל' : ''}',
          style: TextStyle(fontSize: 12, color: done ? s.okInk : s.muted),
        ),
        if ('${c['text']}'.isNotEmpty) SelectableText('${c['text']}', onTap: pin != null ? onShow : null),
        if (c.data()['picture'] == true)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FutureBuilder<Uint8List>(
              future: _artCache['c/${c.id}'] ??= commentPicture(c.id),
              builder: (context, p) => p.hasData
                  ? InkWell(
                      onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(p.data!)))),
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 240, maxHeight: 240),
                          child: ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.memory(p.data!))),
                    )
                  : SizedBox(
                      width: 120,
                      height: 80,
                      child: ColoredBox(color: s.sunk, child: p.hasError ? const Icon(Icons.broken_image_outlined) : null)),
            ),
          ),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: pin != null ? scheme.primary : s.sunk,
          foregroundColor: pin != null ? scheme.onPrimary : s.muted,
          child: Text(pin != null ? '$pin' : (mine ? 'ס' : 'ל'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Opacity(
            opacity: done ? .6 : 1,
            child: pin == null ? bubble : InkWell(onTap: onShow, borderRadius: BorderRadius.circular(10), child: bubble),
          ),
        ),
        if (!mine)
          IconButton(
            tooltip: done ? 'פתיחה מחדש' : 'סימון כטופל',
            icon: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, color: done ? s.okInk : s.muted),
            onPressed: () => setHandled(c, !done).catchError((Object e) {
              if (context.mounted) showError(ScaffoldMessenger.of(context), e, 'הסימון נכשל');
            }),
          ),
      ]),
    );
  }
}

/// A picture with numbered pins at fractions of it (not of the box: the
/// picture is letterboxed), exactly where the customer tapped. With more than
/// one tile the picture is a sheet of [cols] x [rows], read [turns] a row
/// (spinSheetOf): dragging sideways turns it, up and down moves between rows,
/// and a pin shows only on the tile it was placed on.
class PinnedPreview extends StatefulWidget {
  const PinnedPreview(
      {super.key, required this.url, required this.pins, this.cols = 1, this.rows = 1, this.turns = 1, this.frame = 0});
  final String url;
  final int cols, rows, turns;
  final int frame;
  final List<(Offset, String, int)> pins;

  @override
  State<PinnedPreview> createState() => _PinnedPreviewState();
}

class _PinnedPreviewState extends State<PinnedPreview> {
  ImageInfo? _info;
  bool _failed = false;
  ImageStream? _stream;
  late final int _tiles = widget.cols * widget.rows, _turns = widget.turns, _levels = _tiles ~/ _turns;
  late int _frame = widget.frame % _tiles;
  double _drag = 0, _tilt = 0;
  late final _listener = ImageStreamListener(
    (info, _) {
      if (!mounted) return info.dispose();
      setState(() {
        _info?.dispose();
        _info = info;
      });
    },
    onError: (_, _) {
      if (mounted) setState(() => _failed = true);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= NetworkImage(widget.url).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  void _turn(DragUpdateDetails d) {
    _drag += d.delta.dx;
    _tilt += d.delta.dy;
    final px = 360 / _turns; // a full turn per 360 px, like the client's page
    final step = (_drag / px).truncate(), tilt = (_tilt / 40).truncate();
    if (step == 0 && tilt == 0) return;
    _drag -= step * px;
    _tilt -= tilt * 40;
    // Dragging down tips the top towards you: a row seen from higher up.
    final row = (_frame ~/ _turns - tilt).clamp(0, _levels - 1);
    setState(() => _frame = row * _turns + (_frame % _turns - step) % _turns);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.studio;
    final scheme = Theme.of(context).colorScheme;
    final image = _info?.image;
    final Widget child;
    if (_failed) {
      child = Center(child: Icon(Icons.broken_image_outlined, color: s.muted));
    } else if (image == null) {
      child = const Center(child: CircularProgressIndicator());
    } else {
      final g = widget.cols;
      final tile = Size(image.width / g, image.height / widget.rows);
      final src = Offset((_frame % g) * tile.width, (_frame ~/ g) * tile.height) & tile;
      int away(int turn) => turn ~/ _turns == _frame ~/ _turns ? turnsAway(turn, _frame, _turns) : _turns;
      child = GestureDetector(
        onHorizontalDragUpdate: _tiles > 1 && _levels == 1 ? _turn : null,
        onPanUpdate: _levels > 1 ? _turn : null,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: tile,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: CustomPaint(painter: _Tile(image, src))),
              for (final (at, label, turn) in widget.pins)
                if (_tiles == 1 || away(turn) <= 3)
                  Positioned(
                    left: at.dx * tile.width - tile.shortestSide * .04,
                    top: at.dy * tile.height - tile.shortestSide * .04,
                    // Pins placed up to 3 turns away show faded, so every pin is findable while turning.
                    child: Opacity(opacity: _tiles == 1 || away(turn) == 0 ? 1 : .4, child: Container(
                      width: tile.shortestSide * .08,
                      height: tile.shortestSide * .08,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTokens.white, width: tile.shortestSide * .006)),
                      child: Text(label,
                          style: TextStyle(
                              color: scheme.onPrimary, fontWeight: FontWeight.w700, fontSize: tile.shortestSide * .04)),
                    )),
                  ),
            ]),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(color: s.sunk, borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.all(8),
      child: child,
    );
  }
}

/// How many turns apart two frames of the spin are, the short way round.
int turnsAway(int a, int b, int turns) {
  final d = (a - b) % turns;
  return d > turns ~/ 2 ? turns - d : d;
}

class _Tile extends CustomPainter {
  _Tile(this.image, this.src);
  final ui.Image image;
  final Rect src;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawImageRect(image, src, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);

  @override
  bool shouldRepaint(_Tile old) => old.image != image || old.src != src;
}

// shortcut: kept for the session (a few pictures per request); clear it if memory ever matters.
final _artCache = <String, Future<Uint8List>>{};

/// C-11: the client's design pictures from Gift Factory (watermarked); the switch says whether the portal shows each.
class _Artwork extends StatelessWidget {
  const _Artwork({required this.requestId, required this.artwork});
  final String requestId;
  final Map<String, dynamic> artwork;

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    final ids = artwork.keys.toList()..sort((a, b) => '${artwork[a]['name']}'.compareTo('${artwork[b]['name']}'));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('עיצוב ללקוח (${ids.length})', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final id in ids)
              SizedBox(
                width: 160,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: FutureBuilder<Uint8List>(
                        // Keyed by the time Gift Factory sent it, so a replaced picture loads again.
                        future: _artCache['$requestId/$id/${artwork[id]['at']}'] ??= artworkAt(requestId, id),
                        builder: (context, s) => s.hasData
                            ? Image.memory(s.data!, fit: BoxFit.contain)
                            : ColoredBox(color: context.studio.sunk, child: s.hasError ? const Icon(Icons.broken_image_outlined) : null),
                      ),
                    ),
                  ),
                  Text('${artwork[id]['name']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('בפורטל'),
                    value: artwork[id]['show'] == true,
                    onChanged: (v) => showArtwork(requestId, id, v).catchError((Object e) => showError(messenger, e, 'השמירה נכשלה')),
                  ),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }
}
