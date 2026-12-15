import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../gym/intake.dart';
import '../theme.dart';

/// Gym tab: water and protein for today, one tap per glass or scoop.
class IntakeCard extends ConsumerWidget {
  const IntakeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Theme.of(context).colorScheme;
    final i = ref.watch(intakeProvider);
    final n = ref.read(intakeProvider.notifier);
    const blue = Color(0xFF3B82F6), purple = Color(0xFF7C4DFF);

    Widget row({
      required IconData icon,
      required Color color,
      required String label,
      required int value,
      required int goal,
      required String unit,
      required List<(String, VoidCallback)> adds,
      required VoidCallback undo,
    }) {
      final done = value >= goal;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Text(
                  '$value / $goal $unit${done ? ' ✓' : ''}',
                  style: TextStyle(color: done ? color : c.onSurfaceVariant, fontSize: 13, fontFeatures: tabular),
                ),
                const Spacer(),
                if (value > 0)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Take one back',
                    icon: const Icon(Icons.remove_rounded, size: 18),
                    onPressed: undo,
                  ),
                for (final (text, onTap) in adds)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 32),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        onTap();
                      },
                      child: Text(text),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: (value / goal).clamp(0.0, 1.0),
                minHeight: 6,
                color: color,
                backgroundColor: color.withValues(alpha: .15),
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Water & protein today', style: TextStyle(color: c.onSurfaceVariant)),
                const Spacer(),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _goals(context, ref),
                  child: const Text('Targets'),
                ),
              ],
            ),
            row(
              icon: Icons.water_drop_rounded,
              color: blue,
              label: 'Water',
              value: i.water,
              goal: i.waterGoal,
              unit: 'glasses',
              adds: [('+1', () => n.add(water: 1))],
              undo: () => n.add(water: -1),
            ),
            row(
              icon: Icons.egg_alt_rounded,
              color: purple,
              label: 'Protein',
              value: i.protein,
              goal: i.proteinGoal,
              unit: 'g',
              adds: [('+10', () => n.add(protein: 10)), ('+25', () => n.add(protein: 25))],
              undo: () => n.add(protein: -10),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _goals(BuildContext context, WidgetRef ref) async {
  final i = ref.read(intakeProvider);
  final water = TextEditingController(text: '${i.waterGoal}');
  final protein = TextEditingController(text: '${i.proteinGoal}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Daily targets'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: water,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Water (glasses)', hintText: '8'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: protein,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Protein (grams)',
              hintText: '120',
              helperText: 'About 1.6 g per kg of body weight when training',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok != true) return;
  await ref
      .read(intakeProvider.notifier)
      .setGoals(
        water: int.tryParse(water.text.trim()) ?? i.waterGoal,
        protein: int.tryParse(protein.text.trim()) ?? i.proteinGoal,
      );
}
