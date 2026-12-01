// Firebase settings for project duetrack-aace1 (filled in by hand from the
// Firebase console). These are public identifiers, not secrets: access is
// controlled by the Firestore security rules (each user sees only
// users/<their uid>).
//
// TODO(verify): the iOS API key was read off the console screen; if
// Firebase reports an invalid API key on iOS, re-copy it from Google Cloud →
// APIs & Services → Credentials → "iOS key (auto created by Firebase)" →
// Show key. The "...2Oy-HZ4" part may be "20y" (zero) rather than a letter O.
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => Platform.isIOS ? ios : android;

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyBUWS4UzjMy_9cAko3dRvG1WMBaa21XQto',
    appId: '1:94126514502:android:8e4ea6abf00392ad310547',
    messagingSenderId: '94126514502',
    projectId: 'duetrack-aace1',
    storageBucket: 'duetrack-aace1.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyDRbkhK1sJFmFQbxUc1R1xVSVRI2Oy-HZ4',
    appId: '1:94126514502:ios:2922e8d03744a6fd310547',
    messagingSenderId: '94126514502',
    projectId: 'duetrack-aace1',
    storageBucket: 'duetrack-aace1.firebasestorage.app',
    iosBundleId: 'com.ritul.duetrack',
    iosClientId: '94126514502-ejej948a88uja2viiv9ljgdv4cf41m1b.apps.googleusercontent.com',
  );
}
