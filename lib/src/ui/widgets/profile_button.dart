import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../sheets/google_auth.dart';

/// Your photo at the top right of each tab. Opens Profile and settings.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = ref.watch(googleAuthProvider).profile?.photoUrl;
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        label: 'Profile and settings',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.push('/settings'),
          child: Padding(
            // A 48 pt tap area around the 36 pt photo.
            padding: const EdgeInsets.all(6),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: c.primary.withValues(alpha: .12),
              backgroundImage: photo == null ? null : NetworkImage(photo),
              child: photo == null ? Icon(Icons.person_rounded, color: c.primary, size: 22) : null,
            ),
          ),
        ),
      ),
    );
  }
}
