import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../sheets/category_guess.dart';
import '../../sheets/spend_log.dart';
import '../../sms/bank_sms.dart';
import '../../sms/sms_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/tip.dart';

/// Opens Add expense filled in from [t]. Marks it done once saved.
Future<void> addFromSms(BuildContext context, WidgetRef ref, BankTxn t) async {
  // Pick "how I paid" from the bank that sent the SMS, if the sheet has it.
  final cols = ref.read(spendLogProvider).value?.table.choiceColumns ?? const [];
  final via = cols.isEmpty ? null : choiceForSms(cols.first.choices, t.sender, t.body);
  final saved = await context.push<bool>(
    Uri(
      path: '/quick-add',
      queryParameters: {
        'amount': '${t.amount}',
        if (t.merchant.isNotEmpty) 'desc': t.merchant,
        'date': t.date.toIso8601String(),
        'via': ?via,
      },
    ).toString(),
  );
  if (saved == true) await ref.read(smsSettingsProvider.notifier).handle([t.id]);
}

/// Payments found in bank SMS, waiting to be added or ignored.
class SmsScreen extends ConsumerWidget {
  const SmsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(smsTxnsProvider);
    final log = ref.watch(spendLogProvider).value;
    final history = log == null ? const <({String desc, String cat})>[] : categoryHistory(log.table);
    final choices = log?.table.tagColumn?.choices ?? const <String>[];
    final c = Theme.of(context).colorScheme;
    final list = txns.value ?? const <BankTxn>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('From your bank SMS'),
        actions: [
          if (list.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(smsSettingsProvider.notifier).handle(list.map((t) => t.id)),
              child: const Text('Ignore all'),
            ),
        ],
      ),
      body: txns.isLoading && list.isEmpty
          ? const SkeletonList(rows: 5, header: false)
          : list.isEmpty
          ? const EmptyState(
              icon: Icons.mark_chat_read_outlined,
              title: 'All caught up',
              message: 'New payments from your bank SMS show up here.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                Text(
                  'Only read on this phone. Nothing is added until you tap Add.',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                ),
                const SizedBox(height: 12),
                for (final (i, t) in list.indexed)
                  FadeSlideIn(
                    index: i,
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.merchant.isEmpty ? 'Payment' : t.merchant,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                                      ),
                                      Text(
                                        [
                                          DateFormat('d MMM, h:mm a').format(t.date),
                                          t.sender,
                                          ?guessCategory(t.merchant, history: history, choices: choices),
                                        ].join(' · '),
                                        style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  money(t.amount),
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, fontFeatures: tabular),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () => showDialog(
                                    context: context,
                                    builder: (d) => AlertDialog(
                                      title: Text(t.sender),
                                      content: Text(t.body),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close')),
                                      ],
                                    ),
                                  ),
                                  child: const Text('See SMS'),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () => ref.read(smsSettingsProvider.notifier).handle([t.id]),
                                  style: TextButton.styleFrom(foregroundColor: c.onSurfaceVariant),
                                  child: const Text('Ignore'),
                                ),
                                const SizedBox(width: 4),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                                  onPressed: () => addFromSms(context, ref, t),
                                  child: const Text('Add'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Home: new SMS payments to review, or (once) an offer to turn this on.
class SmsHomeCard extends ConsumerWidget {
  const SmsHomeCard({super.key});

  static const _offerKey = 'sms-offer';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!smsSupported) return const SizedBox.shrink();
    final s = ref.watch(smsSettingsProvider);
    if (s == null) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;

    if (!s.on) {
      return _OfferCard(dismissKey: _offerKey);
    }
    final list = ref.watch(smsTxnsProvider).value ?? const <BankTxn>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final total = list.fold(0.0, (a, t) => a + t.amount);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: c.primaryContainer,
      child: InkWell(
        onTap: () => context.push('/sms'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(Icons.sms_outlined, color: c.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${list.length} new ${list.length == 1 ? 'payment' : 'payments'} from bank SMS',
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.onPrimaryContainer),
                    ),
                    Text(
                      '${money(total)} · tap to add them to your sheet',
                      style: TextStyle(color: c.onPrimaryContainer.withValues(alpha: .8), fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferCard extends ConsumerWidget {
  final String dismissKey;
  const _OfferCard({required this.dismissKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _Dismissible(
      id: dismissKey,
      builder: (dismiss) {
        final c = Theme.of(context).colorScheme;
        return Card(
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.sms_outlined, color: c.primary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Pick up expenses from bank SMS', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'When your bank texts "Rs 250 debited… SWIGGY", DueTrack suggests it, ready to add in one tap. SMS are only read on this phone.',
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 13, height: 1.4),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: dismiss, child: const Text('Not now')),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () async {
                        final ok = await ref.read(smsSettingsProvider.notifier).turnOn();
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('SMS permission was not given. You can turn this on later in Profile.'),
                            ),
                          );
                        }
                      },
                      child: const Text('Turn on'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shows [builder] until its dismiss callback is called (remembered).
class _Dismissible extends ConsumerWidget {
  final String id;
  final Widget Function(VoidCallback dismiss) builder;
  const _Dismissible({required this.id, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seen = ref.watch(seenTipsProvider);
    if (seen == null || seen.contains(id)) return const SizedBox.shrink();
    return builder(() => ref.read(seenTipsProvider.notifier).dismiss(id));
  }
}
