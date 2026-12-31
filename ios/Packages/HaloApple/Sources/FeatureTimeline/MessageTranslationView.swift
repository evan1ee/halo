#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI
@preconcurrency import Translation

/// The translation the person asked for, under the message's own words, which always stay. Labelled as a translation: it can be wrong.
struct MessageTranslationView: View {
    let row: TimelineRow
    let model: TimelineViewModel

    var body: some View {
        if let state = model.translations.state(of: row) {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Divider()
                content(state)
            }
        }
    }

    @ViewBuilder private func content(_ state: TimelineTranslationModel.State) -> some View {
        switch state {
        case .working: note(String(localized: "Translating…", bundle: .module))
        case .done(let translation):
            Label(String(localized: "Translated from \(Self.name(translation.languages.source))", bundle: .module), systemImage: "translate")
                .labelStyle(BubbleLabelStyle())
                .font(HaloTypography.caption)
                .foregroundStyle(HaloBubbleSecondaryInk())
                .timelineMetadata()
            Text(translation.text)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("translation-text")
        case .sameLanguage(let language): note(String(localized: "Already in \(Self.name(language))", bundle: .module))
        case .unsupported(let languages):
            note(String(localized: "Your device can't translate \(Self.name(languages.source)) into \(Self.name(languages.target)).", bundle: .module))
        case .unknownLanguage: note(String(localized: "The language of this message isn't clear.", bundle: .module))
        case .notDownloaded: retry(String(localized: "The language wasn't downloaded.", bundle: .module))
        case .failed: retry(String(localized: "Couldn't translate this message.", bundle: .module))
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(HaloTypography.caption)
            .foregroundStyle(HaloBubbleSecondaryInk())
            .fixedSize(horizontal: false, vertical: true)
            .timelineMetadata()
            .accessibilityIdentifier("translation-note")
    }

    @ViewBuilder private func retry(_ text: String) -> some View {
        note(text)
        Button { model.translations.translate(row) } label: {
            Label(String(localized: "Try again", bundle: .module), systemImage: "arrow.clockwise")
                .labelStyle(BubbleLabelStyle())
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloBubbleAccentInk())
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("translation-retry")
    }

    private static func name(_ language: String) -> String { Locale.current.localizedString(forIdentifier: language) ?? language }
}

/// Lets iOS ask the person to download the languages a translation needs: only a view can.
struct TranslationDownloadModifier: ViewModifier {
    let model: TimelineTranslationModel

    func body(content: Content) -> some View {
        let languages = model.download
        content.translationTask(languages.map {
            TranslationSession.Configuration(source: Locale.Language(identifier: $0.source), target: Locale.Language(identifier: $0.target))
        }) { session in
            guard let languages else { return }
            var isReady = false
            do {
                try await session.prepareTranslation()
                isReady = true
            } catch {
                // The person said no, or it failed: the message offers to try again.
            }
            await model.downloadEnded(languages, isReady: isReady)
        }
    }
}
#endif
