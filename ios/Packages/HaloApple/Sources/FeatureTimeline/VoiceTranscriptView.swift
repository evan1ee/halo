#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Icon and title side by side: a list spreads them apart to line up with its rows.
struct BubbleLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: HaloSpacing.xxs) {
            configuration.icon.accessibilityHidden(true)
            configuration.title
        }
    }
}

/// What a voice message says, under its waveform. Labelled as a transcript: the device made it, and it can be wrong.
/// Tapping a word plays the message from there.
struct VoiceTranscriptView: View {
    let row: TimelineRow
    let model: TimelineViewModel

    private static let scheme = "halo-voice"

    var body: some View {
        switch model.transcripts.display(for: row) {
        case .nothing: EmptyView()
        case .offer:
            action(String(localized: "Transcribe", bundle: .module), "text.quote", identifier: "transcript-offer")
        case .working:
            note(String(localized: "Transcribing…", bundle: .module), identifier: "transcript-working")
        case .gettingLanguage:
            note(String(localized: "Getting the language…", bundle: .module), identifier: "transcript-working")
        case .noWords:
            note(String(localized: "No words recognized", bundle: .module), identifier: "transcript-none")
        case .failed:
            VStack(alignment: .leading, spacing: 0) {
                note(String(localized: "Couldn't transcribe this message.", bundle: .module), identifier: "transcript-failed")
                action(String(localized: "Try again", bundle: .module), "arrow.clockwise", identifier: "transcript-retry")
            }
        case .text(let transcript): words(transcript)
        }
    }

    private func words(_ transcript: VoiceTranscript) -> some View {
        let isLong = transcript.text.count > TimelineTranscriptModel.foldedLength
        let isFolded = model.transcripts.isFolded(row, transcript)
        return VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            Label(String(localized: "Transcript", bundle: .module), systemImage: "text.quote")
                .labelStyle(BubbleLabelStyle())
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .accessibilityHidden(true)
            Text(Self.linked(transcript))
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .tint(HaloColor.textPrimary)
                .lineLimit(isFolded ? 5 : nil)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.openURL, OpenURLAction { url in
                    guard let start = Self.start(of: url) else { return .discarded }
                    model.mediaState.playAudio(row, from: start)
                    return .handled
                })
                // Otherwise VoiceOver reads every word as a link of its own.
                .accessibilityRepresentation {
                    Text("Transcript: \(transcript.text)", bundle: .module)
                        .accessibilityIdentifier("transcript-text")
                }
            if isLong {
                Button { model.transcripts.toggleFold(row) } label: {
                    Text(isFolded ? String(localized: "Show more", bundle: .module) : String(localized: "Show less", bundle: .module))
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.accent)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("transcript-fold")
            }
            MessageTranslationView(row: row, model: model)
        }
    }

    private func note(_ text: String, identifier: String) -> some View {
        Text(text)
            .font(HaloTypography.caption)
            .foregroundStyle(HaloColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .timelineMetadata()
            .accessibilityIdentifier(identifier)
    }

    private func action(_ title: String, _ symbol: String, identifier: String) -> some View {
        Button { model.transcripts.transcribe(row) } label: {
            Label(title, systemImage: symbol)
                .labelStyle(BubbleLabelStyle())
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.accent)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    static func linked(_ transcript: VoiceTranscript) -> AttributedString {
        var result = AttributedString()
        for (index, segment) in transcript.segments.enumerated() {
            let text = index == 0 ? String(segment.text.drop(while: \.isWhitespace)) : segment.text
            var part = AttributedString(text)
            part.link = URL(string: "\(scheme):\(segment.start)")
            result += part
        }
        return result
    }

    static func start(of url: URL) -> TimeInterval? {
        guard url.scheme == scheme else { return nil }
        return TimeInterval(url.absoluteString.dropFirst(scheme.count + 1))
    }
}
#endif
