import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/repo.dart';
import 'theme.dart';

/// الشات بين الراكب والسواق. بيشتغل بس أثناء الرحلة، ومن غير ما حد يشوف
/// رقم التاني.
class ChatScreen extends StatefulWidget {
  final String rideId;
  final String otherName;
  final List<String> quickReplies;
  const ChatScreen({super.key, required this.rideId, required this.otherName, required this.quickReplies});

  /// ردود سريعة للراكب.
  static const riderReplies = ['أنا مستني تحت', 'إنت فين؟', 'اتصل بيا لما توصل', 'لابس قميص أزرق'];

  /// ردود سريعة للسواق.
  static const driverReplies = ['أنا وصلت', 'قدامي 5 دقايق', 'إنت فين بالظبط؟', 'الطريق زحمة شوية'];

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _sending) return;
    if (t.length > 500) {
      showMsg(context, 'الرسالة طويلة، خليها أقل من 500 حرف');
      return;
    }
    setState(() => _sending = true);
    try {
      await Repo.instance.sendMessage(widget.rideId, t);
      _text.clear();
    } catch (_) {
      if (mounted) showMsg(context, 'الرسالة ماتبعتتش. الشات بيقفل لما الرحلة تخلص.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final me = Repo.instance.uid;
    return Scaffold(
      appBar: AppBar(title: Text('رسايل مع ${widget.otherName}')),
      body: StreamBuilder<Ride?>(
        stream: Repo.instance.watchRide(widget.rideId),
        builder: (context, rideSnap) {
          final open = rideSnap.data?.status.isActive ?? true;
          return Column(children: [
            Expanded(
              child: StreamBuilder<List<ChatMessage>>(
                stream: Repo.instance.watchMessages(widget.rideId),
                builder: (context, snap) {
                  final msgs = snap.data ?? const [];
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scroll.hasClients) {
                      _scroll.animateTo(_scroll.position.maxScrollExtent,
                          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
                    }
                  });
                  if (msgs.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('ابعت رسالة لـ ${widget.otherName}. أرقام التليفون مش بتظهر في الشات.',
                            textAlign: TextAlign.center),
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length,
                    itemBuilder: (context, i) {
                      final m = msgs[i];
                      final mine = m.from == me;
                      return Align(
                        alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
                          decoration: BoxDecoration(
                            color: mine ? qafMidnight : s.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(m.text, style: TextStyle(color: mine ? qafIvory : s.onSurface)),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (!open)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('الرحلة خلصت، والشات اتقفل.'),
              )
            else ...[
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final q in widget.quickReplies)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(label: Text(q), onPressed: () => _send(q)),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLength: 500,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: const InputDecoration(
                            hintText: 'اكتب رسالة...', counterText: '', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'ابعت',
                      onPressed: _sending ? null : () => _send(_text.text),
                      icon: const Icon(Icons.send),
                    ),
                  ]),
                ),
              ),
            ],
          ]);
        },
      ),
    );
  }
}
