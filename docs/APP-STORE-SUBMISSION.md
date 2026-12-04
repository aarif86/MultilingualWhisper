# Nasar Flow: App Store submission pack

Drafted 4 Dec 2026. Target: submit before 18 Dec 2026. Nothing here is submitted. Aarif says yes first.

## What is verified and what is not

- Verified from code and CI: letter and symbol keyboard layer exists and is unit tested, privacy manifests (app, keyboard, widgets), encryption flag, no network code in the keyboard or widgets, model files are public on GitHub Releases (about 190 MB each, not 400 MB).
- NOT verified on a real iPhone: Flow background session, keyboard insert, Live Activity. Test these on TestFlight before submitting.
- NOT verified: that flow.nasar.sg/privacy and flow.nasar.sg/support load. Open both in a browser first.

## Why the icon is a placeholder in App Store Connect

The icon in the repo is valid. App Store Connect shows a placeholder until a build is attached to the version. Last TestFlight upload was 12 Sep 2026, and TestFlight builds expire after 90 days (about 11 Dec). Run the "Release to TestFlight" workflow on main after the fixes merge, wait for processing, then pick that build under Build in the 1.0 version page.

## App Store Connect checklist (Aarif)

1. Privacy Policy URL: https://flow.nasar.sg/privacy
2. Support URL: https://flow.nasar.sg/support
3. App Privacy: Data Not Collected (no tracking, nothing sent off the phone).
4. Export compliance: the app sets ITSAppUsesNonExemptEncryption to false, so answer No to non-exempt encryption.
5. Age rating: answer No to everything (no user generated content shared, no web access, no gambling). Expect 4+.
6. Price: Free. No in-app purchases.
7. Category: Productivity. Secondary: Utilities.
8. Screenshots: take real ones from a TestFlight build on the iPhone (guideline 2.3.3). 6.9 inch (1320x2868) is the required size. Suggested set: Home with a finished dictation, language picker, keyboard in Messages, Custom Dictionary, History.
9. Select the new build, then Add for Review. Do not press Submit until the review notes below are pasted.

## Description (draft)

Nasar Flow turns your voice into text, fully on your phone. Speak Singlish, Malay, Arabic or English, even mixed in one sentence, and get clean text without sending a single word to the cloud.

- Works offline after a one time model download
- Understands lah, leh, lor and local words, and never rewrites your dialect
- Custom Dictionary for names and places
- Nasar Flow keyboard so you can dictate in Messages, Notes and any app
- History with the original raw text always kept
- Siri and Shortcuts, widget and Lock Screen controls

No account. No ads. No tracking. Free.

## Keywords (draft, 100 characters max)

dictation,voice typing,speech to text,Singlish,Malay,Arabic,offline,transcribe,keyboard,Singapore

## Review notes (paste into App Review Information)

Nasar Flow is an offline speech to text app. All recognition runs on the device with a Whisper model. No audio or text is ever sent anywhere.

No sign in is needed.

First launch: the app asks to download one speech model (about 190 MB, from our public GitHub release). It needs Wi-Fi once. After that it works in airplane mode. Tap Get in onboarding, wait for the progress bar to finish, then tap the record button on Home and speak. The transcript appears on screen.

Keyboard (optional): Settings, General, Keyboard, Keyboards, Add New Keyboard, Nasar Flow, then turn on Allow Full Access. The keyboard has full letter, number and symbol keys that work without Full Access. Full Access is only used so the keyboard can share the finished dictation with the app through an App Group. The keyboard contains no network code and does not collect anything the user types. iOS does not let any keyboard use the microphone, so the keyboard asks the main app to record. The app uses the audio background mode so a dictation started from the keyboard keeps recording after the user returns to the text field. A Live Activity shows when the microphone is on.

Microphone permission is requested the first time the user records.
