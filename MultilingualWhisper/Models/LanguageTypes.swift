import Foundation

/// The set of GGML models the app can load into a WhisperEngine.
///
/// Note: the spec this app was built from also had a separate top-level
/// `ModelType` enum duplicating this. They're merged into one type here —
/// two enums for "which model" was a bug waiting to happen (the settings
/// picker and the transcription engine would drift), not a feature.
enum WhisperModelType: String, CaseIterable, Codable, Identifiable {
    case singlish
    case malay
    case arabic
    case english
    case multilingual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .singlish: return "Singlish Model"
        case .malay: return "Malay Model"
        case .arabic: return "Arabic Model"
        case .english: return "English Model"
        case .multilingual: return "Multilingual Model"
        }
    }

    /// File name the app stores the downloaded GGML weights under, on-device.
    var localFileName: String {
        switch self {
        case .singlish: return "ggml-small-singlish.bin"
        case .malay: return "ggml-small-malay.bin"
        case .arabic: return "ggml-small-arabic.bin"
        case .english: return "ggml-small.en.bin"
        case .multilingual: return "ggml-small.bin"
        }
    }

    /// Language hint passed to whisper_full_params.language. All five models
    /// here are fine-tunes/builds of the multilingual whisper-small checkpoint,
    /// so a hint measurably improves accuracy over "auto" — but this is only
    /// a *hint*: whisper.cpp will still emit whatever script it decodes.
    /// `nil` means "let whisper auto-detect".
    var languageHint: String? {
        switch self {
        case .singlish: return "en"
        case .malay: return "ms"
        case .arabic: return "ar"
        case .english: return "en"
        case .multilingual: return nil
        }
    }

    /// The language a user means when they pin this model. nil for the models that
    /// are not tied to one language.
    var pinnedLanguage: LanguageType? {
        switch self {
        case .singlish: return .singlish
        case .malay: return .malay
        case .arabic: return .arabic
        case .english, .multilingual: return nil
        }
    }

    /// Seeds whisper.cpp's `initial_prompt` for this model - see `Constants` for
    /// the idea. **Temporarily disabled (always nil)**: shipping this alongside
    /// a real-device report of "nothing shows up at all" - a much bigger,
    /// stranger failure than an accuracy tweak should ever cause - and it's the
    /// one change in that build that was already flagged as unverified and that
    /// exercises genuinely new native decoder behavior (these custom-converted
    /// models had *never* been run with a non-nil initial_prompt before). Not
    /// confirmed as the actual cause yet - re-enable (return
    /// `Constants.singlishInitialPrompt` / `arabicInitialPrompt` again) only
    /// after the debug log from a real device points elsewhere, or after
    /// deliberately re-testing this in isolation.
    var initialPrompt: String? {
        switch self {
        case .singlish, .malay, .arabic, .english, .multilingual: return nil
        }
    }

    var remoteURL: URL? { Constants.modelRemoteURLs[self] }
    var expectedChecksum: String? { Constants.modelChecksums[self] }
    var approxSizeBytes: Int64 { Constants.modelApproxSizeBytes[self] ?? 0 }
}

/// Language tag stored on each saved Transcription, for display/filtering in History.
/// This is a *label*, distinct from WhisperModelType (which model produced the text) —
/// e.g. Malay embedded in otherwise Singlish speech stays on the Singlish model but is
/// still tagged `.malay`/`.mixed`; only *dominant*, unmixed Malay actually routes to the
/// dedicated `.malay` model. See `LanguageClassifier.swift`.
enum LanguageType: String, Codable, CaseIterable, Identifiable {
    case singlish = "Singlish"
    case malay = "Malay"
    case arabic = "Arabic"
    case english = "English"
    case mixed = "Mixed"
    case unknown = "Unknown"

    var id: String { rawValue }
}

/// User-facing language routing mode, set in Settings.
enum LanguageMode: String, Codable, CaseIterable, Identifiable {
    case auto = "Auto-Detect (Recommended)"
    case forceSinglish = "Force Singlish"
    case forceMalay = "Force Malay"
    case forceArabic = "Force Arabic"
    case forceEnglish = "Force English"
    case multilingual = "Multilingual"

    var id: String { rawValue }

    /// The model this mode pins to, or nil when the mode is `.auto` and routing
    /// should defer to LanguageClassifier instead.
    var pinnedModel: WhisperModelType? {
        switch self {
        case .auto: return nil
        case .forceSinglish: return .singlish
        case .forceMalay: return .malay
        case .forceArabic: return .arabic
        case .forceEnglish: return .english
        case .multilingual: return .multilingual
        }
    }
}
