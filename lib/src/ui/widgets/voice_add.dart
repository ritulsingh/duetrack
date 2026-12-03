import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../sheets/spoken.dart';

/// Listens for an expense ("250 Swiggy") and returns what was understood,
/// or null if cancelled.
Future<Spoken?> listenForExpense(BuildContext context) {
  HapticFeedback.mediumImpact();
  return showModalBottomSheet<Spoken>(
    context: context,
    useRootNavigator: true,
    isDismissible: true,
    builder: (_) => const _VoiceSheet(),
  );
}

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> with SingleTickerProviderStateMixin {
  final _stt = SpeechToText();
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  String _words = '';
  String? _problem;
  bool _listening = false;
  double _level = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _pulse.dispose();
    _stt.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _problem = null;
      _words = '';
    });
    final ok = await _stt.initialize(
      onError: (e) {
        if (mounted) setState(() => _problem = 'Didn\'t catch that. Tap the mic and try again.');
      },
      onStatus: (s) {
        if (mounted) setState(() => _listening = s == 'listening');
      },
    );
    if (!ok) {
      if (mounted) {
        setState(() => _problem = 'Voice isn\'t available. Allow microphone access for DueTrack in settings.');
      }
      return;
    }
    await _stt.listen(
      onResult: (r) {
        if (!mounted) return;
        setState(() => _words = r.recognizedWords);
        if (r.finalResult) _finish();
      },
      onSoundLevelChange: (l) {
        if (mounted) setState(() => _level = l);
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
        localeId: 'en_IN',
        pauseFor: const Duration(seconds: 2),
        listenFor: const Duration(seconds: 15),
      ),
    );
  }

  void _finish() {
    final s = parseSpoken(_words);
    if (s.amount == null) {
      setState(
        () => _problem = _words.isEmpty
            ? 'Didn\'t hear anything. Tap the mic and try again.'
            : 'Heard "$_words" but no amount. Try "250 Swiggy".',
      );
      return;
    }
    HapticFeedback.lightImpact();
    Navigator.pop(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final glow = (_level.clamp(-2, 10) + 2) / 12; // sound level → 0..1
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _problem == null ? 'Say the amount and what it was' : 'Try again',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            const SizedBox(height: 4),
            Text(
              'For example "250 Swiggy" or "1200 Amazon yesterday"',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 28),
            GestureDetector(
              onTap: () {
                if (_listening) {
                  _stt.stop();
                } else {
                  _start();
                }
              },
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (_, _) {
                  final p = _pulse.value;
                  return SizedBox(
                    width: 150,
                    height: 150,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (_listening)
                          for (final o in [0.0, .5])
                            Container(
                              width: 84 + 60 * ((p + o) % 1) + 20 * glow,
                              height: 84 + 60 * ((p + o) % 1) + 20 * glow,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.primary.withValues(alpha: .18 * (1 - (p + o) % 1)),
                              ),
                            ),
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _problem != null ? c.surfaceContainerHigh : c.primary,
                            boxShadow: [
                              BoxShadow(color: c.primary.withValues(alpha: .3), blurRadius: 18 * math.max(.3, glow)),
                            ],
                          ),
                          child: Icon(
                            _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                            size: 38,
                            color: _problem != null ? c.primary : c.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                _problem ?? (_words.isEmpty ? (_listening ? 'Listening…' : 'Starting…') : '"$_words"'),
                key: ValueKey(_problem ?? _words),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _words.isNotEmpty && _problem == null ? 22 : 14,
                  fontWeight: _words.isNotEmpty && _problem == null ? FontWeight.w700 : FontWeight.w500,
                  color: _problem != null ? c.error : c.onSurface,
                ),
              ),
            ),
            if (_words.isNotEmpty && _listening) ...[
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
                onPressed: () {
                  _stt.stop();
                  _finish();
                },
                child: const Text('Done'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
