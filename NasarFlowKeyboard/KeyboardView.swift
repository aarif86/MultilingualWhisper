import SwiftUI
import UIKit

struct KeyboardView: View {
    // SwiftUI's own open-URL mechanism, not a UIKit call - see the comment on
    // `startFlowButton` for why this replaced two failed UIKit-level attempts.
    @Environment(\.openURL) private var openURL

    /// What this keyboard's main control should show - session state comes
    /// from FlowSessionState (shared with the main app via the App Group),
    /// computed by KeyboardViewController since it also needs to layer in a
    /// couple of local-only states (optimistic "just tapped, waiting for the
    /// app to confirm" and "waiting for a transcription result") that aren't
    /// worth persisting to shared state for.
    enum FlowUIState {
        case inactive
        case readyToListen
        case listening(elapsed: TimeInterval)
        case transcribing
        case failed
    }

    let hasFullAccess: Bool
    /// Voice controls or the compact letter / symbol layer - see KeyboardTyping.
    let layer: KeyboardTyping.Layer
    /// Letter keys show and type capitals (one-shot shift, or the field's own
    /// auto-capitalisation rule for this cursor position).
    let shifted: Bool
    /// What the undo row just removed, offered back once.
    let undoneText: String?
    let onToggleLetters: () -> Void
    let onToggleSymbols: () -> Void
    let onToggleShift: () -> Void
    let onKey: (String) -> Void
    let onBackspace: () -> Void
    let onReturn: () -> Void
    let onRedo: () -> Void
    let lastInsertedText: String?
    /// A spelling fix the user made by hand to the last insert, offered for the
    /// Custom Dictionary - see CorrectionLearner.
    let suggestedCorrection: CorrectionLearner.Correction?
    /// A command-mode utterance the app could not match to any command.
    let unrecognizedCommand: String?
    /// A command that was understood but had nothing to act on.
    let commandNotice: String?
    let flowState: FlowUIState
    /// The style pill: what the user picked, and what `auto` resolves to for
    /// the current field - see DictationStyle.
    let style: DictationStyle
    let resolvedStyle: DictationStyle
    let onCycleStyle: () -> Void
    let onStartListening: () -> Void
    /// Long-press on the mic: the next utterance is a VoiceCommand.
    let onStartCommand: () -> Void
    let onInsertUnrecognized: () -> Void
    let onDismissUnrecognized: () -> Void
    let onDismissNotice: () -> Void
    let onStopListening: () -> Void
    let onUndoInsert: () -> Void
    let onLearnCorrection: () -> Void
    let onDismissCorrection: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if layer == .voice && !hasFullAccess {
                fullAccessNeeded
            } else {
                switch flowState {
                case .listening(let elapsed):
                    listeningPanel(elapsed: elapsed)
                default:
                    // A finished dictation is inserted the instant it's ready
                    // (see KeyboardViewController.autoInsertPendingResult) - this
                    // row is the confirmation of what just got typed, and the
                    // one-tap fix if it heard you wrong.
                    if let unrecognizedCommand {
                        unrecognizedRow(unrecognizedCommand)
                    } else if let commandNotice {
                        noticeRow(commandNotice)
                    } else if let suggestedCorrection {
                        learnRow(suggestedCorrection)
                    } else if let lastInsertedText {
                        undoInsertRow(lastInsertedText)
                    } else if let undoneText {
                        redoRow(undoneText)
                    }
                    flowStrip
                    typingLayer
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Look (kept in step with the app: one gold accent, terracotta only for recording)

    private enum Look {
        static let gold = Color(red: 0x8E / 255, green: 0x6E / 255, blue: 0x1A / 255)
        /// Gloss for the mic key: same mid stop as `gold`, so the white glyph keeps its contrast.
        static let goldGloss = RadialGradient(
            colors: [Color(red: 0xC7 / 255, green: 0x9C / 255, blue: 0x3A / 255), gold,
                     Color(red: 0x6F / 255, green: 0x54 / 255, blue: 0x12 / 255)],
            center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: 60)
        static let recording = Color(red: 0xA2 / 255, green: 0x3B / 255, blue: 0x2E / 255)
        /// Letter keys: white in light mode, the system's grey in dark mode.
        static let key = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.42, green: 0.42, blue: 0.44, alpha: 1) : .white })
        /// Function keys (shift, delete, 123, return).
        static let functionKey = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.27, green: 0.27, blue: 0.29, alpha: 1) : UIColor(red: 0.68, green: 0.70, blue: 0.74, alpha: 1) })
    }

    // MARK: - Flow strip (state, and the style pill)

    private var stripText: String {
        switch flowState {
        case .inactive: return recentlyTimedOut ? "Flow turned itself off" : "Flow is off"
        case .readyToListen:
            if let minutes = minutesUntilIdleTimeout { return "Flow on \u{00B7} off in \(minutes) min" }
            return "Flow on \u{00B7} ready"
        case .listening: return "Listening"
        case .transcribing: return "Transcribing\u{2026}"
        case .failed: return "Couldn't transcribe that"
        }
    }

    private var stripDotColor: Color {
        switch flowState {
        case .inactive: return .secondary
        case .readyToListen, .transcribing: return Look.gold
        case .listening: return Look.recording
        case .failed: return .orange
        }
    }

    private var flowStrip: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(stripDotColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(stripText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if case .inactive = flowState, !hasFullAccess {
                Button {
                    onToggleLetters()
                } label: {
                    Text("Allow Full Access")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Look.gold, in: Capsule())
                }
                .buttonStyle(.plain)
            } else if case .inactive = flowState {
                Button {
                    DebugLogger.shared.log("Start Flow tapped, opening \(DictationHandoff.startFlowURL) via SwiftUI openURL", category: "keyboard")
                    openURL(DictationHandoff.startFlowURL)
                } label: {
                    Text("Start Flow")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Look.gold, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                stylePill
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 26)
    }

    // MARK: - Listening: a waveform and one large Stop

    private func listeningPanel(elapsed: TimeInterval) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                waveform
                Text(FlowSessionState.utteranceIsCommand ? "Command" : "Listening")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Look.recording)
            }
            .padding(.top, 10)

            Text(FlowSessionState.utteranceIsCommand
                 ? "Say a command, then tap Stop. \(Int(elapsed))s"
                 : "Say it, then pause and it types itself. \(Int(elapsed))s")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Button {
                onStopListening()
            } label: {
                Label("Stop", systemImage: "stop.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Look.recording, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .accessibilityLabel("Stop listening")

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// A gentle moving bar meter. It shows that the mic is live; it is not a
    /// measured level.
    private var waveform: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<14, id: \.self) { index in
                    let phase = sin(t * 5 + Double(index) * 0.8)
                    Capsule()
                        .fill(Look.recording)
                        .frame(width: 3, height: 8 + 18 * CGFloat(abs(phase)))
                }
            }
            .frame(height: 28)
        }
        .accessibilityHidden(true)
    }

    // MARK: - The mic key

    private var micKeyLabel: String {
        switch flowState {
        case .inactive: return "Start Flow"
        case .readyToListen, .failed: return "Dictate"
        case .listening: return "Stop"
        case .transcribing: return "Transcribing"
        }
    }

    private var micKey: some View {
        Button {
            switch flowState {
            case .inactive:
                openURL(DictationHandoff.startFlowURL)
            case .readyToListen, .failed:
                onStartListening()
            case .listening:
                onStopListening()
            case .transcribing:
                break
            }
        } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(Look.goldGloss, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Look.gold.opacity(0.5), radius: 5, y: 3)
        }
        .buttonStyle(.plain)
        // Long-press = command mode. Kept on the same control so the boundary
        // between "dictate" and "command" is the gesture itself, never a guess
        // about the words (see VoiceCommand).
        .highPriorityGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
            if case .readyToListen = flowState { onStartCommand() }
        })
        .accessibilityLabel(micKeyLabel)
        .accessibilityHint("Hold for a voice command")
    }

    /// "Pick the style before you speak" (Cleft) - one tap cycles Auto / Chat /
    /// Email / Notes / Exact, and Auto shows what it has settled on for this
    /// field so a wrong guess is visible before, not after, the dictation.
    private var stylePill: some View {
        Button {
            onCycleStyle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: resolvedStyle.symbolName)
                Text(style == .auto ? "Auto \u{00B7} \(resolvedStyle.displayName)" : style.displayName)
            }
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Look.functionKey.opacity(0.35), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Style: \(style == .auto ? "Auto, \(resolvedStyle.displayName)" : style.displayName)")
        .accessibilityHint("Tap to change how dictation is formatted")
    }

    /// Into the letter layer - fix a word without leaving this keyboard.
    private var lettersToggle: some View {
        Button {
            onToggleLetters()
        } label: {
            Text("ABC")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.thinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Type with letter keys")
    }

    // MARK: - Letter / symbol layer (KeyboardTyping)

    private var typingLayer: some View {
        VStack(spacing: 6) {
            let rows = layer == .symbols ? KeyboardTyping.symbolRows : KeyboardTyping.letterRows
            keyRow(rows[0])
            keyRow(rows[1]).padding(.horizontal, 16)
            HStack(spacing: 4) {
                if layer == .letters {
                    specialKey(systemImage: shifted ? "shift.fill" : "shift", label: "Shift", action: onToggleShift)
                        .frame(width: 42)
                } else {
                    specialKey(text: "ABC", label: "Letters", action: onToggleSymbols)
                        .frame(width: 42)
                }
                keyRow(rows[2])
                specialKey(systemImage: "delete.left", label: "Delete", action: onBackspace)
                    .frame(width: 42)
            }
            HStack(spacing: 4) {
                specialKey(text: layer == .symbols ? "ABC" : "123", label: layer == .symbols ? "Letters" : "Numbers", action: onToggleSymbols)
                    .frame(width: 46)
                key(",", insert: ",")
                    .frame(width: 34)
                specialKey(text: "space", label: "Space", isFunction: false) { onKey(" ") }
                key(".", insert: ".")
                    .frame(width: 34)
                specialKey(systemImage: "return", label: "Return", action: onReturn)
                    .frame(width: 46)
                micKey
                    .frame(width: 52)
            }
        }
    }

    private func keyRow(_ keys: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { key in
                self.key(shifted && layer == .letters ? key.uppercased() : key, insert: key)
            }
        }
    }

    private func key(_ title: String, insert: String) -> some View {
        Button {
            onKey(insert)
        } label: {
            Text(title)
                .font(.system(size: 21))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(Look.key, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func specialKey(text: String? = nil, systemImage: String? = nil, label: String, isFunction: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Image(systemName: systemImage)
                } else {
                    Text(text ?? "")
                }
            }
            .font(.system(size: 15))
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(isFunction ? Look.functionKey : Look.key, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 0, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// The other half of undo: what was just removed can come straight back.
    private func redoRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.uturn.forward")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Removed")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(text)
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
            Button("Put back") { onRedo() }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    // Two prior UIKit-level attempts (extensionContext.open, then walking the
    // responder chain to invoke UIApplication's openURL: dynamically) both
    // confirmed-on-device did nothing - no crash, no error, app never
    // foregrounded. SwiftUI's `\.openURL` environment action is a genuinely
    // different code path, not just another way to call the same restricted
    // UIKit API - it's the same mechanism that lets a `Link` open its
    // containing app from inside a WidgetKit widget, another context where
    // direct UIApplication calls don't work. Confirmed working on-device for
    // this exact call shape.
    private var startFlowButton: some View {
        VStack(spacing: 4) {
            Button {
                DebugLogger.shared.log("Start Flow tapped, opening \(DictationHandoff.startFlowURL) via SwiftUI openURL", category: "keyboard")
                openURL(DictationHandoff.startFlowURL)
            } label: {
                Label("Start Flow", systemImage: "waveform")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)

            Text(recentlyTimedOut
                 ? "Flow turned itself off after a while without dictation - start it again when you need it"
                 : "Turns on dictation for every app - open Nasar Flow once, then come back here")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var listenButton: some View {
        VStack(spacing: 4) {
            Button {
                onStartListening()
            } label: {
                Label("Tap to speak", systemImage: "mic.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            // Long-press = command mode. Kept on the same control so the
            // boundary between "dictate" and "command" is the gesture itself,
            // never a guess about the words (see VoiceCommand).
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onStartCommand() })

            if let minutes = minutesUntilIdleTimeout {
                Text("Flow turns off in \(minutes) min if unused - tap to speak keeps it on")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("Stop talking and it types itself. Hold for a command: new line, delete that\u{2026}")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    /// The app heard a command-mode utterance but matched no command. Say what it
    /// heard and let the user decide - insert it as text, or drop it.
    private func unrecognizedRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "questionmark.circle")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Not a command I know")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\u{201C}\(text)\u{201D}")
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
            Button("Insert") { onInsertUnrecognized() }
                .buttonStyle(.bordered)
                .controlSize(.small)
            Button {
                onDismissUnrecognized()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Dismiss")
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    private func noticeRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
                .lineLimit(2)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            Button {
                onDismissNotice()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Dismiss")
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Idle timeout hints (read straight from the shared state; the
    // controller re-creates this view on every tick, so they stay current)

    /// Minutes left before the app ends the session for inactivity, only once
    /// that is close enough to be worth saying (five minutes or less).
    private var minutesUntilIdleTimeout: Int? {
        guard let deadline = FlowSessionState.idleDeadline else { return nil }
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0, remaining <= 5 * 60 else { return nil }
        return max(1, Int((remaining / 60).rounded(.up)))
    }

    private var recentlyTimedOut: Bool {
        guard let at = FlowSessionState.lastIdleTimeoutAt else { return false }
        return Date().timeIntervalSince(at) < 10 * 60
    }

    private func listeningButton(elapsed: TimeInterval) -> some View {
        Button {
            onStopListening()
        } label: {
            // "stop.fill" - the same icon RecordButton already uses for its
            // own in-progress-recording state, not "waveform" (which reads as
            // a passive "it's on" indicator rather than a control you can
            // tap to stop).
            Label(
                FlowSessionState.utteranceIsCommand
                    ? "Say a command\u{2026} \(Int(elapsed))s - tap to stop"
                    : "Listening\u{2026} \(Int(elapsed))s - tap to stop",
                systemImage: "stop.fill"
            )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .tint(.red)
    }

    private var transcribingView: some View {
        Label("Transcribing\u{2026}", systemImage: "ellipsis")
            .font(.headline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
    }

    private var failedButton: some View {
        Button {
            onStartListening()
        } label: {
            Label("Couldn't transcribe that - tap to try again", systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .tint(.orange)
    }

    /// Wispr Flow's "Add to Dictionary" pill, triggered by what the user actually
    /// fixed rather than by a settings screen. One tap teaches the app; the
    /// dictionary applies it to every future dictation.
    private func learnRow(_ correction: CorrectionLearner.Correction) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "text.book.closed")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Teach Nasar Flow this spelling?")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(correction.heard) → \(correction.corrected)")
                    .font(.subheadline)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
            Button("Add") { onLearnCorrection() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            Button {
                onDismissCorrection()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Not now")
        }
        .padding(8)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }

    private func undoInsertRow(_ text: String) -> some View {
        Button(role: .destructive) {
            onUndoInsert()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.backward")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Not what you said? Tap to remove")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(text)
                        .font(.subheadline)
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var fullAccessNeeded: some View {
        VStack(spacing: 6) {
            Text("Enable Full Access")
                .font(.headline)
            Text("Settings > Keyboard > Keyboards > Nasar Flow > Allow Full Access. Needed only so the keyboard can share your dictation with the app. Nothing you type or say leaves your phone.")
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            lettersToggle
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("Inactive") {
    KeyboardView(
        hasFullAccess: true,
        layer: .voice,
        shifted: false,
        undoneText: nil,
        onToggleLetters: {},
        onToggleSymbols: {},
        onToggleShift: {},
        onKey: { _ in },
        onBackspace: {},
        onReturn: {},
        onRedo: {},
        lastInsertedText: nil,
        suggestedCorrection: nil,
        unrecognizedCommand: nil,
        commandNotice: nil,
        flowState: .inactive,
        style: .auto,
        resolvedStyle: .notes,
        onCycleStyle: {},
        onStartListening: {},
        onStartCommand: {},
        onInsertUnrecognized: {},
        onDismissUnrecognized: {},
        onDismissNotice: {},
        onStopListening: {},
        onUndoInsert: {},
        onLearnCorrection: {},
        onDismissCorrection: {}
    )
    .frame(height: 216)
}

#Preview("Listening") {
    KeyboardView(
        hasFullAccess: true,
        layer: .voice,
        shifted: false,
        undoneText: nil,
        onToggleLetters: {},
        onToggleSymbols: {},
        onToggleShift: {},
        onKey: { _ in },
        onBackspace: {},
        onReturn: {},
        onRedo: {},
        lastInsertedText: nil,
        suggestedCorrection: nil,
        unrecognizedCommand: nil,
        commandNotice: nil,
        flowState: .listening(elapsed: 4),
        style: .messaging,
        resolvedStyle: .messaging,
        onCycleStyle: {},
        onStartListening: {},
        onStartCommand: {},
        onInsertUnrecognized: {},
        onDismissUnrecognized: {},
        onDismissNotice: {},
        onStopListening: {},
        onUndoInsert: {},
        onLearnCorrection: {},
        onDismissCorrection: {}
    )
    .frame(height: 216)
}

#Preview("After insert") {
    KeyboardView(
        hasFullAccess: true,
        layer: .voice,
        shifted: false,
        undoneText: nil,
        onToggleLetters: {},
        onToggleSymbols: {},
        onToggleShift: {},
        onKey: { _ in },
        onBackspace: {},
        onReturn: {},
        onRedo: {},
        lastInsertedText: "Bismillah, let's go makan lah",
        suggestedCorrection: nil,
        unrecognizedCommand: nil,
        commandNotice: nil,
        flowState: .readyToListen,
        style: .auto,
        resolvedStyle: .messaging,
        onCycleStyle: {},
        onStartListening: {},
        onStartCommand: {},
        onInsertUnrecognized: {},
        onDismissUnrecognized: {},
        onDismissNotice: {},
        onStopListening: {},
        onUndoInsert: {},
        onLearnCorrection: {},
        onDismissCorrection: {}
    )
    .frame(height: 216)
}

#Preview("Letters") {
    KeyboardView(
        hasFullAccess: true,
        layer: .letters,
        shifted: true,
        undoneText: nil,
        onToggleLetters: {},
        onToggleSymbols: {},
        onToggleShift: {},
        onKey: { _ in },
        onBackspace: {},
        onReturn: {},
        onRedo: {},
        lastInsertedText: nil,
        suggestedCorrection: nil,
        unrecognizedCommand: nil,
        commandNotice: nil,
        flowState: .readyToListen,
        style: .auto,
        resolvedStyle: .notes,
        onCycleStyle: {},
        onStartListening: {},
        onStartCommand: {},
        onInsertUnrecognized: {},
        onDismissUnrecognized: {},
        onDismissNotice: {},
        onStopListening: {},
        onUndoInsert: {},
        onLearnCorrection: {},
        onDismissCorrection: {}
    )
    .frame(height: 216)
}
