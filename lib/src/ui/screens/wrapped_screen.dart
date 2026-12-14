import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../diary/diary.dart';
import '../../gym/gym_progress.dart';
import '../../sheets/google_auth.dart';
import '../../sheets/spend_log.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'diary_screen.dart';

String _tonnes(double kg) => kg >= 1000 ? '${num1(kg / 1000)} t' : '${kg.round()} kg';

/// One story card: a colour, a big number and a few lines.
class _Story {
  final List<Color> colors;
  final IconData icon;
  final String kicker;
  final String big;
  final String caption;
  final List<(String, String)> facts;
  final String share;

  const _Story({
    required this.colors,
    required this.icon,
    required this.kicker,
    required this.big,
    required this.caption,
    this.facts = const [],
    required this.share,
  });
}

List<_Story> _stories(YearWrap w, String? name) {
  final y = w.year;
  final out = <_Story>[
    _Story(
      colors: const [Color(0xFF0F766E), Color(0xFF059669)],
      icon: Icons.card_giftcard_rounded,
      kicker: name == null ? 'Your year' : "$name's year",
      big: '$y',
      caption: 'Money, loans and the gym, wrapped. Swipe to see it.',
      share: 'My $y wrapped from DueTrack',
    ),
  ];
  if (w.hasMoney) {
    out.add(
      _Story(
        colors: const [Color(0xFFEA580C), Color(0xFFF59E0B)],
        icon: Icons.receipt_long_rounded,
        kicker: 'You spent',
        big: money(w.spent),
        caption: '${w.expenses} expenses logged',
        facts: [for (final (i, c) in w.topCategories.indexed) ('#${i + 1} ${c.key}', money(c.value))],
        share: 'I logged ${w.expenses} expenses in $y',
      ),
    );
    out.add(
      _Story(
        colors: const [Color(0xFFBE185D), Color(0xFFF43F5E)],
        icon: Icons.local_fire_department_rounded,
        kicker: 'Biggest moments',
        big: w.biggest == null ? '-' : money(w.biggest!.amount),
        caption: w.biggest == null
            ? ''
            : 'Your biggest expense${w.biggest!.what.isEmpty ? '' : ': ${w.biggest!.what}'}, ${DateFormat('d MMM').format(w.biggest!.date)}',
        facts: [
          if (w.favouritePlace != null) ('Your regular', '${w.favouritePlace} · ${w.favouriteCount}×'),
          if (w.priciestMonth != null)
            ('Priciest month', '${DateFormat('MMMM').format(w.priciestMonth!)} · ${money(w.priciestMonthSpent)}'),
        ],
        share: 'My $y in spending',
      ),
    );
  }
  if (w.hasLoans) {
    out.add(
      _Story(
        colors: const [Color(0xFF1D4ED8), Color(0xFF0EA5E9)],
        icon: Icons.account_balance_rounded,
        kicker: 'You paid off',
        big: money(w.paid),
        caption: 'across ${w.payments} payment${w.payments == 1 ? '' : 's'}, every one on the record',
        facts: [
          ('Loans closed', w.loansCleared.isEmpty ? 'Next year 💪' : '${w.loansCleared.length} 🎉'),
          for (final l in w.loansCleared.take(3)) ('', l),
          if (w.loansCleared.length > 3) ('', '+ ${w.loansCleared.length - 3} more'),
        ],
        share: 'I paid off ${money(w.paid)} of loans in $y',
      ),
    );
  }
  if (w.hasGym) {
    out.add(
      _Story(
        colors: const [Color(0xFF6D28D9), Color(0xFFA855F7)],
        icon: Icons.fitness_center_rounded,
        kicker: 'In the gym',
        big: '${w.workouts} workout${w.workouts == 1 ? '' : 's'}',
        caption: '${_tonnes(w.volume)} moved over ${w.sets} sets',
        facts: [
          ('Level', '${w.level} · ${w.levelTitle}'),
          ('Best streak', '${w.bestStreak} day${w.bestStreak == 1 ? '' : 's'}'),
          if (w.heaviestLift != null) ('Heaviest lift', '${w.heaviestLift} · ${num1(w.heaviestKg)} kg'),
          if (w.favouriteWorkout != null) ('Favourite day', w.favouriteWorkout!),
        ],
        share: 'I did ${w.workouts} workouts and moved ${_tonnes(w.volume)} in $y 💪',
      ),
    );
  }
  if (w.hasBody) {
    final diff = w.weightEnd! - w.weightStart!;
    out.add(
      _Story(
        colors: const [Color(0xFF0369A1), Color(0xFF22D3EE)],
        icon: Icons.monitor_weight_outlined,
        kicker: 'Your body',
        big: '${diff > 0 ? '+' : ''}${num1(diff)} kg',
        caption: 'from ${num1(w.weightStart!)} kg to ${num1(w.weightEnd!)} kg',
        share: 'My body in $y',
      ),
    );
  }
  out.add(
    _Story(
      colors: const [Color(0xFF0F766E), Color(0xFF34D399)],
      icon: Icons.celebration_rounded,
      kicker: 'That was $y',
      big: 'See you in ${y + 1}',
      caption: 'Keep logging. Next year’s wrapped is already being written.',
      facts: [
        if (w.hasMoney) ('Spent', money(w.spent)),
        if (w.hasLoans) ('Paid off', money(w.paid)),
        if (w.hasGym) ('Workouts', '${w.workouts}'),
      ],
      share:
          'My $y wrapped: ${[if (w.hasLoans) '${money(w.paid)} of loans paid', if (w.hasGym) '${w.workouts} workouts'].join(', ')}',
    ),
  );
  return out;
}

/// Your year as swipeable cards, each one shareable as an image.
class WrappedScreen extends ConsumerStatefulWidget {
  final int year;
  const WrappedScreen({super.key, required this.year});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> {
  final _pager = PageController();
  final _keys = <int, GlobalKey>{};
  var _page = 0;
  var _sharing = false;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _share(_Story s) async {
    setState(() => _sharing = true);
    try {
      final boundary = _keys[_page]!.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/wrapped-${widget.year}-$_page.png');
      await file.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: s.share,
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spends = ref.watch(spendEntriesProvider);
    final loading = ref.watch(spendLogProvider).isLoading;
    final name = ref.watch(googleAuthProvider).profile?.name?.split(' ').first;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.year} wrapped')),
      body: LedgerView(
        builder: (context, ledger) {
          final w = wrapYear(ledger, spends ?? const [], widget.year);
          if (w.isEmpty && !loading) {
            return EmptyState(
              icon: Icons.card_giftcard_rounded,
              title: 'Nothing to wrap yet',
              message: 'Log expenses, payments and workouts in ${widget.year} and your year will show up here.',
            );
          }
          final stories = _stories(w, name);
          final page = _page.clamp(0, stories.length - 1);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (var i = 0; i < stories.length; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: i <= page
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (loading)
                const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)),
              Expanded(
                child: PageView.builder(
                  controller: _pager,
                  itemCount: stories.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 4 / 5,
                        child: RepaintBoundary(
                          key: _keys.putIfAbsent(i, GlobalKey.new),
                          child: _StoryCard(story: stories[i], year: widget.year),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: page == 0
                              ? null
                              : () => _pager.previousPage(
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOut,
                                ),
                          child: const Text('Back'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _sharing ? null : () => _share(stories[page]),
                          icon: const Icon(Icons.ios_share_rounded),
                          label: const Text('Share'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: page == stories.length - 1
                              ? null
                              : () =>
                                    _pager.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                          child: const Text('Next'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  final _Story story;
  final int year;
  const _StoryCard({required this.story, required this.year});

  @override
  Widget build(BuildContext context) {
    const fg = Colors.white;
    final soft = fg.withValues(alpha: .8);
    return Container(
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(colors: story.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(story.icon, color: fg, size: 34),
          const Spacer(),
          Text(
            story.kicker,
            style: TextStyle(color: soft, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              story.big,
              style: const TextStyle(
                color: fg,
                fontSize: 54,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
                fontFeatures: tabular,
              ),
            ),
          ),
          if (story.caption.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(story.caption, style: TextStyle(color: soft, fontSize: 15, height: 1.3)),
          ],
          if (story.facts.isNotEmpty) ...[
            const SizedBox(height: 18),
            for (final (k, v) in story.facts.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Text(k, style: TextStyle(color: soft, fontSize: 14)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        v,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const Spacer(),
          Row(
            children: [
              Text(
                'DueTrack',
                style: TextStyle(color: soft, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text('$year wrapped', style: TextStyle(color: soft)),
            ],
          ),
        ],
      ),
    );
  }
}
