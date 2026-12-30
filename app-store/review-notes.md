# Jingle review notes

Native app only. Bundle `app.jingle.ios`, widget `app.jingle.ios.widgets`, App Group `group.app.jingle.ios`, team `5L6NK453V3`. Version 1.0.0 (2).

No login. No purchase. No account deletion flow.

## What to try

1. Open Jingle. Allow notifications. On iOS 26, allow Alarms.
2. Alarms tab: the seeded alarm is 6:00 AM on weekdays. Add a one-time alarm two minutes ahead.
3. Timers tab: start 15m, or start a 1 minute custom timer.
4. Lock the phone and wait. Stop or dismiss from the alert, the Live Activity, or the app.
5. Settings (gear on Alarms) opens the privacy policy.

Siri: “Start a 2 hour timer in Jingle” or “Set an alarm in Jingle.”

## How ringing works

- iOS 26 with Alarms allowed: AlarmKit schedules the alarm or timer. That alert can appear on the Lock Screen, including when the Ring/Silent switch is on silent.
- iOS 17 through 25, or Alarms denied: Jingle schedules a Time Sensitive local notification with the chosen tone. The Ring/Silent switch can mute that notification sound. Focus can hide the alert.
- While Jingle is open, the app also plays the tone and shows Dismiss or Stop. Stop on a timer also silences the AlarmKit alert.
- After a wake has started, the `audio` background mode keeps that audible tone playing if you leave the app. Jingle does not play silent audio to stay alive in the background.
- Critical Alerts are not used and are not requested.

Please do not treat Silent-mode or Focus delivery as guaranteed unless Alarms are allowed on iOS 26. Even then, Focus can hide an alert.

## Background audio (guideline 2.5.4)

`UIBackgroundModes` includes `audio` only so a ringing alarm or timer can keep playing after the screen locks or the person leaves Jingle. The session uses Playback and Mix With Others so a Clock alarm at the same minute can still sound. There is no inaudible keep-alive loop.

## Permissions

- Notifications, including Time Sensitive
- Alarms (AlarmKit) on iOS 26
- Live Activities
- App Group for widgets and Live Activities

No camera, microphone, location, tracking, or contacts.

## Export compliance

`ITSAppUsesNonExemptEncryption` is false. No custom cryptography.

## Content rights

Wake tones are original recordings by Matthew Finley. No third-party music.
