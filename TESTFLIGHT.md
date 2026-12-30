# Ship Jingle to TestFlight

The App Store build is the native app in `ios-native/`, not the Expo tree. Team `5L6NK453V3` already owns App IDs `app.jingle.ios` and `app.jingle.ios.widgets`. Do not commit Apple passwords, API keys, `.p8` keys, or provisioning profiles. The source is public under the MIT license; signing material stays out of git.

Bundle id: `app.jingle.ios`

## 1. Finish the Apple account

1. Enroll the Individual membership at [developer.apple.com/programs/enroll](https://developer.apple.com/programs/enroll/).
2. Use the Apple ID that should own the app. Individual accounts use a person's legal name as the seller.
3. Wait until Apple says the membership is active. Certificates and TestFlight stay locked before that.

## 2. Create the app record

1. Sign in to [App Store Connect](https://appstoreconnect.apple.com/).
2. Identifiers: register an explicit App ID `app.jingle.ios`. Do not use a wildcard. Capabilities: none beyond the defaults. Push is off; Jingle uses local notifications only.
3. Apps: new iOS app.
   - Name: Jingle
   - Primary language: English
   - Bundle ID: `app.jingle.ios`
   - SKU: `jingle-ios`
4. Leave the build empty until EAS uploads one. Export compliance is already answered in the app (`ITSAppUsesNonExemptEncryption` is false). There is no custom encryption.
5. App Privacy: Data Not Collected. Jingle has no account, analytics, or advertising. Paste the privacy policy URL. After this repo is public, use `https://github.com/m-fin/jingle-ios/blob/main/PRIVACY.md`, or host [PRIVACY.md](PRIVACY.md) on your own https page. The same text is in the app under Settings → Privacy policy. Optional: set `EXPO_PUBLIC_PRIVACY_POLICY_URL` in `.env.local` (see `.env.example`) so Settings can open that page. Do not commit `.env.local`.
6. Support URL: `https://github.com/m-fin/jingle-ios`. Age rating: no restricted content. The app does not use Sign in with Apple, payments, or tracking.

## 3. Connect EAS once

On a machine with the repo:

```bash
npm install
npm install -g eas-cli
eas login
eas init
```

`eas init` writes an EAS project id into `app.json`. That id is not a secret. Do not run `eas init` with a token checked into git, and do not commit `credentials.json`, `.p8`, or `.mobileprovision` files. Those are gitignored.

`eas.json` uses remote versioning. EAS stores the iOS build number for the production profile, so TestFlight builds increment without hand-editing the repo.

## 4. Build for TestFlight

```bash
eas build --platform ios --profile production
```

The production profile is `distribution: store` with `autoIncrement`. EAS will ask for the Apple team the first time and can create the distribution certificate and provisioning profile. Let EAS hold those credentials. They never belong in this repo.

The build runs on Expo's Macs. A Linux checkout cannot compile the iOS binary locally.

## 5. Upload

When the build status is finished:

```bash
eas submit --platform ios --profile production
```

Choose the build you just made. EAS will ask for an App Store Connect app if it cannot infer one. After the upload processes, the build appears in App Store Connect under TestFlight. Processing often takes a few minutes and sometimes longer.

## 6. Install

1. App Store Connect → Jingle → TestFlight.
2. Internal testing: add yourself. Internal testers must be App Store Connect users on the team.
3. Install TestFlight on the iPhone, accept the invite, install Jingle.
4. Open Jingle, allow notifications, and leave the clock on the nightstand if you want it to ring in the app. Locking the phone hands the alarm to a local notification.

Smoke test:

- The seeded alarm is 6:00 AM, weekdays, Dawn, snooze 9 minutes.
- Edit the time, repeat days, sound, snooze, and machine mode, then save.
- Toggle an alarm off and on.
- Tap Dark. The face goes black. Tap to bring it back.
- Preview a tone in the editor.
- Tap Try this wake on the clock. The ringing screen says PREVIEW, plays the tone, and Done leaves the alarm unchanged.
- Set an alarm one minute ahead and confirm the ringing screen, snooze, and I'm up.

## Platform limits to know before the pitch

- **Silent switch.** While Jingle is open, playback is set to play in silent mode and the clock stays awake. The Xcode app in `ios-native/` also rings on a locked phone with the switch on silent when Alarms are allowed (iOS 26) or when Jingle is left running. The Expo app still hands a locked phone to a local notification, which the Ring/Silent switch can mute. Critical Alerts (`com.apple.developer.usernotifications.critical-alerts`) are not requested.
- **Notification length.** Custom sounds must be under 30 seconds. Jingle's tones are original and shorter than that. The in-app ringing screen loops the tone until you snooze or get up. A locked phone plays the tone once.
- **64 pending notifications.** iOS keeps at most 64 scheduled local notifications. Jingle caps what it schedules and prefers the real alarm over machine mode if a phone is full of repeats.
- **Time Sensitive.** Alarm notifications use Time Sensitive interruption level so they can surface during Focus when the person allows it. Focus can still be configured to hide them.
- **No push server.** Remote notifications are disabled in the config plugin. There is nothing to host.

## Native archive

1. Open `ios-native/Jingle.xcodeproj` on a Mac with Xcode 16 or newer.
2. Confirm team `5L6NK453V3` on Jingle and JingleWidgets.
3. Confirm App Group `group.app.jingle.ios` on both App IDs.
4. Run the locked-phone checks in [ios-native/README.md](ios-native/README.md), including a timer.
5. Product → Archive, then distribute to App Store Connect.

Do not archive the Expo `ios/` tree for this release.

## Still needed before the App Store

- Create the App Store Connect record for `app.jingle.ios`. The App IDs already exist on team `5L6NK453V3`.
- Confirm App Group `group.app.jingle.ios` is assigned to the app and the widget.
- Create App Store profiles, or let Xcode automatic signing create them at archive.
- Screenshots of the timers build, including a Timers shot. Listing text is in [app-store/listing.md](app-store/listing.md).
- Update https://matthewfinley.org/privacy/ and https://matthewfinley.org/support/ so they mention timers.
- App Privacy: Data Not Collected. Age rating, price, and content rights in App Store Connect.
- Do not add Critical Alerts.

