import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/store.dart';
import 'ledger_merge.dart';

enum CloudStatus { unavailable, signedOut, syncing, synced, offline, error }

class CloudState {
  final CloudStatus status;
  final String? email;
  final DateTime? lastSynced;
  final String? error;
  const CloudState(this.status, {this.email, this.lastSynced, this.error});
}

final cloudSyncProvider = NotifierProvider<CloudSync, CloudState>(CloudSync.new);

/// Keeps loans, EMIs, cards and payments in Firestore under the signed-in
/// Google account (`users/{uid}/data/ledger`), so they survive a new phone and
/// stay the same on every phone.
///
/// The phone keeps its own copy and works offline; the newest copy wins,
/// and the very first time a phone links to an account both copies are
/// merged so nothing is lost.
class CloudSync extends Notifier<CloudState> {
  static const _linkedKey = 'duetrack.cloud.uid';
  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _docSub;
  User? _user;

  @override
  CloudState build() {
    if (Firebase.apps.isEmpty) return const CloudState(CloudStatus.unavailable);
    LedgerNotifier.onLocalChange = _push;
    _authSub = FirebaseAuth.instance.authStateChanges().listen(_onUser);
    ref.onDispose(() {
      _authSub?.cancel();
      _docSub?.cancel();
      LedgerNotifier.onLocalChange = null;
    });
    return const CloudState(CloudStatus.signedOut);
  }

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('data').doc('ledger');

  LedgerNotifier get _ledger => ref.read(ledgerProvider.notifier);

  Future<void> _onUser(User? user) async {
    await _docSub?.cancel();
    _docSub = null;
    _user = user;
    if (user == null) {
      state = const CloudState(CloudStatus.signedOut);
      return;
    }
    state = CloudState(CloudStatus.syncing, email: user.email);
    try {
      await _link(user);
    } catch (e) {
      debugPrint('Cloud link failed: $e');
      state = CloudState(CloudStatus.offline, email: user.email, error: '$e');
    }
    // Live updates: another phone saved something newer.
    _docSub = _doc(user.uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snap) async {
            if (snap.metadata.hasPendingWrites) {
              state = CloudState(CloudStatus.syncing, email: user.email);
              return;
            }
            final data = snap.data();
            if (data != null) {
              final cloudStamp = (data['updatedAt'] as num?)?.toInt() ?? 0;
              if (cloudStamp > await LedgerStamp.get()) {
                await _ledger.replaceFromCloud(_parse(data), cloudStamp);
              }
            }
            state = CloudState(
              snap.metadata.isFromCache ? CloudStatus.offline : CloudStatus.synced,
              email: user.email,
              lastSynced: snap.metadata.isFromCache ? state.lastSynced : DateTime.now(),
            );
          },
          onError: (Object e) {
            state = CloudState(CloudStatus.error, email: user.email, error: '$e');
          },
        );
  }

  Future<void> _link(User user) async {
    final prefs = await SharedPreferences.getInstance();
    final firstTime = prefs.getString(_linkedKey) != user.uid;
    final local = await _ledger.current();
    final localStamp = await LedgerStamp.get();
    final snap = await _doc(user.uid).get();
    final data = snap.data();

    if (data == null) {
      // Nothing in the cloud yet: upload this phone's data.
      await _write(user.uid, local, localStamp == 0 ? DateTime.now().millisecondsSinceEpoch : localStamp);
    } else {
      final cloud = _parse(data);
      final cloudStamp = (data['updatedAt'] as num?)?.toInt() ?? 0;
      if (firstTime && hasUserData(local)) {
        // First link on this phone: keep everything from both sides.
        final merged = mergeLedgers(cloud, local);
        final stamp = DateTime.now().millisecondsSinceEpoch;
        await _ledger.replaceFromCloud(merged, stamp);
        await _write(user.uid, merged, stamp);
      } else if (cloudStamp > localStamp || firstTime) {
        await _ledger.replaceFromCloud(cloud, cloudStamp);
      } else if (localStamp > cloudStamp) {
        await _write(user.uid, local, localStamp);
      }
    }
    await prefs.setString(_linkedKey, user.uid);
  }

  Ledger _parse(Map<String, dynamic> data) => Ledger.fromJson(Map<String, dynamic>.from(data['ledger'] as Map));

  Future<void> _write(String uid, Ledger ledger, int stamp) =>
      _doc(uid).set({'ledger': ledger.toJson(), 'updatedAt': stamp, 'device': Platform.operatingSystem});

  /// Uploads a change made on this phone. Firestore queues it while offline
  /// and sends it when the connection is back.
  void _push(Ledger ledger, int stamp) {
    final user = _user;
    if (user == null) return;
    state = CloudState(CloudStatus.syncing, email: user.email, lastSynced: state.lastSynced);
    _write(user.uid, ledger, stamp).catchError((Object e) {
      state = CloudState(CloudStatus.error, email: user.email, error: '$e');
    });
  }

  /// Forgets which account this phone was linked to, so the next sign-in
  /// merges instead of overwriting. Data on the phone is kept.
  static Future<void> unlink() async => (await SharedPreferences.getInstance()).remove(_linkedKey);
}
