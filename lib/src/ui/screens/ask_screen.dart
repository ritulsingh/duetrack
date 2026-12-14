import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../data/store.dart';
import '../../diary/diary.dart';
import '../../sheets/google_auth.dart';
import '../widgets/tip.dart';
import 'diary_screen.dart';

/// The free Gemini model, through Firebase AI Logic (no API key in the app).
const assistantModel = 'gemini-3.5-flash-lite';

const _suggestions = [
  'How much did I spend on food this month?',
  'When will I be debt-free?',
  'Which loan should I close first?',
  'Where did most of my money go last month?',
  'What did I lift in my last workout?',
  'How is my gym progress going?',
];

class _Msg {
  final bool mine;
  final String text;
  final bool error;
  const _Msg(this.mine, this.text, {this.error = false});
}

/// Ask anything about your loans, spending and workouts, in plain words.
class AskScreen extends ConsumerStatefulWidget {
  const AskScreen({super.key});

  @override
  ConsumerState<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends ConsumerState<AskScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _stt = SpeechToText();
  final _msgs = <_Msg>[];
  ChatSession? _chat;
  var _busy = false;
  var _listening = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _stt.cancel();
    super.dispose();
  }

  /// Starts the chat with what DueTrack knows, gathered when you first ask.
  Future<ChatSession> _session() async {
    if (_chat != null) return _chat!;
    final ledger = await ref.read(ledgerProvider.future);
    final spends = ref.read(spendEntriesProvider) ?? const <SpendEntry>[];
    final name = ref.read(googleAuthProvider).profile?.name?.split(' ').first;
    final model = FirebaseAI.googleAI().generativeModel(
      model: assistantModel,
      systemInstruction: Content.system('''
You are DueTrack, the personal assistant inside ${name == null ? 'the user' : "$name's"} money and fitness app.
Answer using only the data below. If the answer isn't in it, say so plainly and suggest what to log.
Be short and warm: 1–4 sentences, or a short list when comparing things. No headings.
Money is Indian rupees: write ₹1,23,456 with Indian digit grouping. Add up numbers carefully and show the total.
"This month", "last month" and "yesterday" are relative to today's date below.
For loan advice, explain the trade-off (interest rate, amount left) and leave the choice to the user.
${spends.isEmpty ? 'No spending sheet is connected, so there are no expenses in the data.' : ''}

${assistantContext(ledger, spends, now: DateTime.now())}'''),
    );
    return _chat = model.startChat();
  }

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || _busy) return;
    HapticFeedback.selectionClick();
    _input.clear();
    setState(() {
      _msgs.add(_Msg(true, q));
      _busy = true;
    });
    _toEnd();
    try {
      final chat = await _session();
      final res = await chat.sendMessage(Content.text(q));
      final text = res.text?.trim();
      setState(
        () => _msgs.add(_Msg(false, text == null || text.isEmpty ? "I couldn't come up with an answer." : text)),
      );
    } catch (e) {
      setState(() => _msgs.add(_Msg(false, _problem(e), error: true)));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  String _problem(Object e) {
    final s = e.toString();
    debugPrint('Ask DueTrack: $s');
    if (RegExp(
      'not been used|disabled|not enabled|PERMISSION.DENIED|403|API_KEY_SERVICE_BLOCKED|firebasevertexai|AI Logic',
      caseSensitive: false,
    ).hasMatch(s)) {
      return 'Gemini isn\'t switched on for DueTrack yet. In the Firebase console, open AI Logic and tap Get started '
          '(choose the free Gemini Developer API). Then ask again.';
    }
    if (RegExp('quota|429|RESOURCE_EXHAUSTED', caseSensitive: false).hasMatch(s)) {
      return 'The free Gemini limit is used up for now. Try again in a minute.';
    }
    if (RegExp('SocketException|network|host lookup|timed out', caseSensitive: false).hasMatch(s)) {
      return "Couldn't reach Gemini. Check your internet and try again.";
    }
    if (RegExp('No Firebase App', caseSensitive: false).hasMatch(s)) {
      return "Cloud isn't set up on this phone, so the assistant can't run.";
    }
    return 'Something went wrong asking Gemini. Try again in a moment.';
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 200,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> _mic() async {
    if (_listening) {
      await _stt.stop();
      setState(() => _listening = false);
      return;
    }
    final ok = await _stt.initialize(
      onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening')) setState(() => _listening = false);
      },
    );
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Voice isn't available. Allow microphone access for DueTrack in settings.")),
        );
      }
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _listening = true);
    await _stt.listen(
      onResult: (r) {
        _input.text = r.recognizedWords;
        if (r.finalResult) {
          setState(() => _listening = false);
          _ask(r.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(partialResults: true, localeId: 'en_IN'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask DueTrack'),
        actions: [
          if (_msgs.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _msgs.clear();
                      _chat = null;
                    }),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                const Tip(
                  'ask-privacy',
                  'To answer, your question and your DueTrack data (loans, expenses, workouts) are sent to Google '
                      "Gemini. It's free, and on the free tier Google may use them to improve its products.",
                  icon: Icons.privacy_tip_outlined,
                ),
                if (_msgs.isEmpty) ...[
                  const SizedBox(height: 12),
                  Icon(Icons.auto_awesome_rounded, size: 40, color: c.primary),
                  const SizedBox(height: 10),
                  const Text(
                    'Ask about your money, loans or workouts',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Type, or tap the mic and say it.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [for (final s in _suggestions) ActionChip(label: Text(s), onPressed: () => _ask(s))],
                  ),
                ],
                for (final m in _msgs) _Bubble(m),
                if (_busy)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 10),
                          Text('Thinking…', style: TextStyle(color: c.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _ask,
                      decoration: InputDecoration(
                        hintText: _listening ? 'Listening…' : 'Ask anything…',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        suffixIcon: IconButton(
                          tooltip: 'Say it',
                          icon: Icon(
                            _listening ? Icons.stop_circle_rounded : Icons.mic_rounded,
                            color: _listening ? c.error : null,
                          ),
                          onPressed: _mic,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _busy ? null : () => _ask(_input.text),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Msg m;
  const _Bubble(this.m);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final bg = m.mine ? c.primary : (m.error ? c.errorContainer : c.surfaceContainerHighest);
    final fg = m.mine ? c.onPrimary : (m.error ? c.onErrorContainer : c.onSurface);
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .82),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(m.mine ? 18 : 4),
            bottomRight: Radius.circular(m.mine ? 4 : 18),
          ),
        ),
        child: SelectableText.rich(
          TextSpan(
            style: TextStyle(color: fg, height: 1.35, fontSize: 15),
            children: richSpans(m.text),
          ),
        ),
      ),
    );
  }
}

/// Light markdown: **bold** and "* " bullets, which Gemini likes to use.
List<TextSpan> richSpans(String text) {
  final lines = text
      .replaceAll('\r', '')
      .split('\n')
      .map((l) {
        final t = l.trimLeft();
        return t.startsWith('* ') || t.startsWith('- ') ? '•  ${t.substring(2)}' : l;
      })
      .join('\n');
  final out = <TextSpan>[];
  final parts = lines.split('**');
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isEmpty) continue;
    out.add(
      TextSpan(
        text: parts[i],
        style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
    );
  }
  return out;
}
