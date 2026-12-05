# Apple Watch companion - scope and status

## What it does (v1)
Tap the mic on the Watch, speak (up to 60 s), tap to stop. The clip goes to the
iPhone, which transcribes it on-device with the same whisper models and routing
as Flow, saves it to History, and sends the text back. The Watch shows it, with
a Send button (share sheet: Messages, Mail, etc.).

Nothing leaves the user's own devices: audio travels Watch to iPhone over
WatchConnectivity, transcription runs on the iPhone.

## Why the iPhone transcribes
The models are far too large for a Watch and the Singlish model is the product.
So the Watch is a remote microphone and screen.

## Hand-off
- Watch: `AVAudioRecorder`, 16 kHz mono 16-bit WAV (what whisper wants), then
  `WCSession.transferFile` with `{id, duration}` metadata. Queued by the system, so it
  survives the iPhone being out of reach.
- iPhone: `WatchBridge` (WCSessionDelegate) copies the file, decodes it
  (`WatchTransfer.floatSamples`), runs the same decode path as `FlowSessionEngine`
  (pinned model or auto routing), inserts a `Transcription`, then replies with
  `sendMessage` (if the Watch is reachable) or `transferUserInfo`.
- The iPhone does NOT publish to the keyboard hand-off or the clipboard. A Watch
  dictation should not appear in someone's text field unasked.

## Limits to know about
- **Background decode is the open risk.** The decode needs the iPhone app to be
  running. With the app in the foreground, or a Flow session on (background audio),
  it should work. With the app suspended, WatchConnectivity wakes it only briefly
  and iOS blocks the GPU in the background, so the clip waits until the app next
  runs. The Watch screen tells the user to keep the app open. Needs a real
  Watch and iPhone to measure; the simulator cannot.
- watchOS mic: recording works only while the Watch app is in the foreground
  (or a workout/audio session), so tap-to-start, tap-to-stop, not hands-free.
- Watch must be paired with an iPhone that has the app installed. Standalone
  (Watch-only) use is out of scope.

## Project changes
- New target `NasarFlowWatch` (watchOS 10, bundle id
  `com.multilingualwhisper.app.watchkitapp`), sources in `NasarFlowWatch/`.
- `MultilingualWhisper/WatchShared/WatchTransfer.swift`: wire format + WAV
  decoder, compiled into both the iPhone and Watch targets, unit-tested.
- `MultilingualWhisper/Services/WatchBridge.swift`: iPhone half, started from
  `MultilingualWhisperApp`.
- Icon: the Gold Glass v3 dark 1024 image, single-size watchOS icon.
- CI: `watch.yml` builds the Watch scheme for the Watch Simulator; `ci.yml`
  covers `WatchBridge` and the unit tests.

## Release embedding (App ID and profile now exist; unverified on a signed archive)
`project.yml` embeds the Watch target, `release.yml` installs the profile from `APPLE_WATCH_PROVISIONING_PROFILE_BASE64`, `exportOptions.plist` maps it. The first signed release run is the proof.

## Previously not done (needed the owner)
- **Embedding in the iPhone app / release.** Needs a new App ID
  `com.multilingualwhisper.app.watchkitapp` with a provisioning profile named
  "Nasar Flow Watch", a new secret and `release.yml` step, and
  `- target: NasarFlowWatch` under the app's dependencies. A signed archive fails
  if the profile is missing, so the Watch target stays standalone until then.
  Nothing has been uploaded to TestFlight or submitted.
- Mic-permission, WatchConnectivity and on-device behaviour: unverified.

## Phase 2
- Watch face complication (second target: a widget extension, own App ID).
- Live Activity on the Watch: iOS 18 / watchOS 11 mirror the existing "Flow is
  on" activity into the Smart Stack automatically; a custom small layout via
  `supplementalActivityFamilies` is optional polish.
- Watch history list, language picker, haptics on completion.
