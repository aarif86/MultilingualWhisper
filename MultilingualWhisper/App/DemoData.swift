import Foundation
import SwiftData

#if DEBUG
/// Launch arguments used only by the store-screenshots workflow, on a Simulator
/// debug build. Compiled out of Release, so the App Store binary has none of it.
///   --demo-data       seeds sample history and Custom Dictionary entries
///   --tab <name>      opens on home, dictionary or settings
enum DemoData {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--demo-data")
    }

    static var initialTab: Int {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "--tab"), flag + 1 < arguments.count else { return 0 }
        switch arguments[flag + 1] {
        case "dictionary": return 1
        case "settings": return 2
        default: return 0
        }
    }

    @MainActor
    static func seed(container: ModelContainer, dictionary: CustomDictionaryService) {
        guard isEnabled else { return }
        UserDefaults.standard.set(true, forKey: OnboardingView.completedKey)

        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<Transcription>())) ?? 0
        if existing == 0 {
            let now = Date()
            let samples: [(String, TimeInterval, LanguageType, WhisperModelType, TimeInterval)] = [
                ("Eh bro, I reach already lah, you where? Park at level three, the lift near the 7-Eleven.", 9, .singlish, .singlish, 600),
                ("Boleh tak awak hantar laporan tu sebelum pukul lima petang ini? Terima kasih banyak.", 8, .malay, .malay, 3_600),
                ("Can you move the Thursday meeting to Friday morning? Same room, same time lor.", 7, .singlish, .singlish, 7_200),
                ("السلام عليكم، أنا في الطريق وسأصل خلال عشر دقائق إن شاء الله", 6, .arabic, .arabic, 86_400),
                ("Remind me to buy kopi, kaya and bread on the way home, don't forget leh.", 6, .singlish, .singlish, 90_000),
            ]
            for (text, duration, language, model, secondsAgo) in samples {
                context.insert(Transcription(
                    text: text,
                    duration: duration,
                    languageUsed: language,
                    modelUsed: model,
                    date: now.addingTimeInterval(-secondsAgo)
                ))
            }
            try? context.save()
        }

        if dictionary.entries.isEmpty {
            dictionary.add(original: "Nassar", replacement: "Nasar")
            dictionary.add(original: "Jew Chiat", replacement: "Joo Chiat")
            dictionary.add(original: "Ten Pah", replacement: "Tanjong Pagar")
        }
    }
}
#endif
