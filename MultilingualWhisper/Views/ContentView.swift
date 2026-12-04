import SwiftUI

struct ContentView: View {
    let audioService: AudioService
    let whisperService: WhisperService
    let modelDownloadService: ModelDownloadService
    let customDictionaryService: CustomDictionaryService
    let userLanguageKeywords: UserLanguageKeywords
    let flowSession: FlowSessionEngine
    @Binding var quickDictateActive: Bool
    let quickDictateSessionID: UUID
    @AppStorage(OnboardingView.completedKey) private var hasCompletedOnboarding = false

    /// Shown until finished or skipped; never re-shown afterwards.
    private var showOnboarding: Binding<Bool> {
        Binding(
            get: { !hasCompletedOnboarding },
            set: { if !$0 { hasCompletedOnboarding = true } }
        )
    }

    #if DEBUG
    @State private var selectedTab = DemoData.initialTab
    #else
    @State private var selectedTab = 0
    #endif

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(audioService: audioService, whisperService: whisperService, flowSession: flowSession)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(0)

            NavigationStack {
                CustomDictionaryView(dictionaryService: customDictionaryService, languageKeywords: userLanguageKeywords)
            }
            .tabItem { Label("Dictionary", systemImage: "textformat.abc") }
            .tag(1)

            SettingsView(modelDownloadService: modelDownloadService)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(2)
        }
        .tint(Brand.goldDeep)
        .fullScreenCover(isPresented: $quickDictateActive) {
            QuickDictateView(audioService: audioService, whisperService: whisperService)
                .id(quickDictateSessionID)
        }
        .fullScreenCover(isPresented: showOnboarding) {
            OnboardingView(modelDownloadService: modelDownloadService) {
                hasCompletedOnboarding = true
            }
            .interactiveDismissDisabled()
        }
    }
}
