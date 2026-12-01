// OAuth client IDs from Firebase project duetrack-aace1 (see GOOGLE_SHEETS_SETUP.md).
// Client IDs are public identifiers, not secrets.
// Leave a value empty and the app still opens link-shared sheets read-only.

/// "iOS" OAuth client ID, e.g. 1234-abc.apps.googleusercontent.com
const iosClientId = '94126514502-ejej948a88uja2viiv9ljgdv4cf41m1b.apps.googleusercontent.com';

/// "Web application" OAuth client ID. Android sign-in needs this one.
const webClientId = '94126514502-6ahcub13q2k9qsi4nicq5forkihpctg0.apps.googleusercontent.com';

/// Lets the app read and edit any sheet your Google account can access.
const sheetsScope = 'https://www.googleapis.com/auth/spreadsheets';
