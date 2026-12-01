# Google Sheets sign-in setup

DueTrack opens sheets shared as "Anyone with the link" without signing in, but only read-only.
To **add and edit rows**, or to open **private** sheets, the app signs in with your Google account.
Google needs to know about the app first. You do this once, it's free, and it takes about 15 minutes.

App identifiers you'll need:

| | Value |
|---|---|
| Android package name | `com.ritul.duetrack` |
| iOS bundle ID | `com.ritul.duetrack` |
| Android debug SHA-1 (this Mac) | `56:2E:8E:D7:08:D6:FC:5B:28:A4:3D:05:F8:03:44:D2:B4:F3:DB:B8` |

## 1. Create a Google Cloud project

1. Open <https://console.cloud.google.com/> and sign in with the Google account that owns your sheets.
2. Use the project picker at the top to create a project, for example **DueTrack**.
3. Go to **APIs & Services → Library**, search for **Google Sheets API**, and click **Enable**.

## 2. Set up the consent screen

1. Go to **APIs & Services → OAuth consent screen** (it may be called **Google Auth Platform → Branding**).
2. Choose **External**. Set the app name to **DueTrack** and enter your email address as the support and developer contact.
3. Under **Audience → Test users**, add your own Gmail address, plus anyone else who will use the app.
4. Leave the app in **Testing**. That's fine for personal use (up to 100 test users), and you don't need Google's review.

## 3. Create three OAuth client IDs

Go to **APIs & Services → Credentials → Create credentials → OAuth client ID**, three times:

| Type | Fields |
|---|---|
| **Android** | Package name `com.ritul.duetrack`, SHA-1 from the table above |
| **iOS** | Bundle ID `com.ritul.duetrack` |
| **Web application** | Name only (no URLs needed). Android sign-in needs this one. |

> When you build a release APK with your own signing key, add a second Android client
> with that key's SHA-1 (`keytool -list -v -keystore your-release.jks`).

## 4. Put the IDs in the app

In `lib/src/sheets/google_config.dart`:

```dart
const iosClientId = '<iOS client ID>.apps.googleusercontent.com';
const webClientId = '<Web client ID>.apps.googleusercontent.com';
```

For iOS, also add this to `ios/Runner/Info.plist`, just before the final `</dict>`.
The URL scheme is the iOS client ID written backwards:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>com.googleusercontent.apps.<the part before .apps.googleusercontent.com></string>
    </array>
  </dict>
</array>
```

Then fully rebuild the app (a hot reload isn't enough).

## 5. Use it

1. Open the **Sheets** tab, tap **Sign in with Google**, and allow access to your sheets.
2. Tap **Connect sheet** and paste a link. Any sheet your account can view opens; sheets you can edit get **Add row** and **Save changes**.
3. Pick a tab. Tap **+** to add a row, or tap any row to edit it.

How writing works:
- New rows go right after the last row with data. Columns with formulas, like a `SUMIF` total, are never overwritten.
- Values are entered as if you typed them in Google Sheets, so dates, amounts and number formats behave the same.
