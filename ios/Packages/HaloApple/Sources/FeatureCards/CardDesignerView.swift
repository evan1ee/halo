#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The Card Designer: a pinned live preview stage over a calm grouped studio deck for templates, promise words,
/// look (category, artwork palette, emoji), recipient, and optional expiry with quick duration presets.
/// Presented as a sheet over a chat; `onClose` dismisses it (after Send, or Cancel).
public struct CardDesignerView: View {
    @Bindable var model: CardDesignerViewModel
    let onClose: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight
    @FocusState private var focus: Field?

    private enum Field { case title, description, emoji }

    public init(model: CardDesignerViewModel, onClose: @escaping @MainActor () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }
    private var dark: Bool { colorScheme == .dark }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !isLargeText {
                    CardDesignerPreviewStage(preview: model.preview, isPinned: true) {
                        focus = nil
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: HaloSpacing.l) {
                        if isLargeText {
                            CardDesignerPreviewStage(preview: model.preview, isPinned: false) {
                                focus = nil
                            }
                            .padding(.horizontal, -HaloSpacing.l)
                        }

                        if model.isEncryptionNoticeShown { encryptionNotice }
                        if let error = model.error { errorBanner(error) }
                        gallery
                        words
                        look
                        details
                    }
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.top, HaloSpacing.m)
                    .padding(.bottom, HaloSpacing.xxl)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(HaloColor.bgSecondary)
            .navigationTitle(String(localized: "New card", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module), action: onClose)
                        .accessibilityIdentifier("card-cancel-button")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        focus = nil
                        Task { if await model.send() { onClose() } }
                    } label: {
                        if model.isSending {
                            ProgressView()
                        } else {
                            Text("Send", bundle: .module)
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!model.canSend)
                    .accessibilityIdentifier("card-send-button")
                }
            }
            .haloFeedback(.reaction, trigger: model.selectedTemplate)
            .haloFeedback(.reaction, trigger: model.artwork)
            .haloFeedback(.reaction, trigger: model.emoji)
            .task { await model.load() }
        }
        .accessibilityIdentifier("card-designer")
    }

    // MARK: - Banners

    private var encryptionNotice: some View {
        CardDesignerNoticeBanner(
            systemImage: "lock.open.fill",
            tone: .amber,
            message: String(localized: "This chat isn't encrypted, so the card can be read by the server.", bundle: .module)
        )
        .accessibilityIdentifier("card-unencrypted-notice")
    }

    private func errorBanner(_ message: String) -> some View {
        CardDesignerNoticeBanner(
            systemImage: "exclamationmark.triangle.fill",
            tone: .rose,
            message: message,
            isError: true
        )
        .accessibilityIdentifier("card-designer-error")
    }

    // MARK: - Template Gallery

    private var gallery: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text(String(localized: "Start from", bundle: .module).uppercased())
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .padding(.horizontal, HaloSpacing.xs)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: HaloSpacing.s) {
                    ForEach(model.templates) { template in
                        Button {
                            HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) {
                                model.select(template)
                            }
                        } label: {
                            CardTemplateTile(template: template, selected: model.selectedTemplate == template)
                        }
                        .buttonStyle(.haloPress)
                        .accessibilityLabel(template.localizedTitle)
                        .accessibilityHint(template.localizedDescription)
                        .accessibilityAddTraits(model.selectedTemplate == template ? [.isSelected] : [])
                        .accessibilityIdentifier("card-template-\(template.id)")
                    }
                }
                .padding(.vertical, HaloSpacing.xs)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Promise Words

    private var words: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            CardDesignerSectionCard(
                title: String(localized: "Your promise", bundle: .module),
                trailingLabel: model.titleCharacterCount > 0
                    ? "\(model.titleCharacterCount)/\(CardModule.maximumTitleLength)"
                    : nil
            ) {
                HStack(spacing: HaloSpacing.xs) {
                    TextField(String(localized: "Title", bundle: .module), text: $model.title)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .focused($focus, equals: .title)
                        .submitLabel(.next)
                        .onSubmit { focus = .description }
                        .accessibilityIdentifier("card-title-field")

                    if !model.title.isEmpty {
                        Button {
                            model.title = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, -HaloSpacing.s)
                        .padding(.trailing, -HaloSpacing.s)
                        .accessibilityLabel(String(localized: "Clear title", bundle: .module))
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.m)

                CardDesignerInsetDivider()

                VStack(alignment: .trailing, spacing: HaloSpacing.xs) {
                    TextField(
                        String(localized: "Description (optional)", bundle: .module),
                        text: $model.cardDescription,
                        axis: .vertical
                    )
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(2...5)
                    .focused($focus, equals: .description)
                    .accessibilityIdentifier("card-description-field")

                    if model.descriptionCharacterCount >= 350 || model.descriptionMessage != nil {
                        Text(verbatim: "\(model.descriptionCharacterCount)/\(CardModule.maximumDescriptionLength)")
                            .font(HaloTypography.caption)
                            .foregroundStyle(model.descriptionMessage == nil ? HaloColor.textSecondary : HaloColor.danger)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.m)
            }

            if let message = model.titleMessage { warning(message) }
            if let message = model.descriptionMessage { warning(message) }
        }
    }

    // MARK: - Look (Category, Artwork, Emoji)

    private var look: some View {
        CardDesignerSectionCard(title: String(localized: "Look", bundle: .module)) {
            categoryRow
            CardDesignerInsetDivider(leadingInset: HaloSpacing.m + 28 + HaloSpacing.m)
            artworkRow
            CardDesignerInsetDivider()
            emojiRow
        }
    }

    private var categoryRow: some View {
        let tone = CardDesignerStyle.tone(for: model.category)
        return HStack(spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: model.category.symbolName, tone: tone, size: 28)

            Text("Category", bundle: .module)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)

            Spacer(minLength: HaloSpacing.s)

            Menu {
                Picker(
                    String(localized: "Category", bundle: .module),
                    selection: Binding(get: { model.category }, set: { next in
                        HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { model.choose(category: next) }
                    })
                ) {
                    ForEach(CardModule.Category.allCases, id: \.rawValue) { category in
                        Label(category.displayName, systemImage: category.symbolName).tag(category)
                    }
                }
            } label: {
                HStack(spacing: HaloSpacing.xs) {
                    Text(model.category.displayName)
                        .font(HaloTypography.meta.weight(.semibold))
                        .foregroundStyle(HaloColor.textPrimary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, HaloSpacing.s + 2)
                .frame(minHeight: 36)
                .background(HaloColor.bgSecondary, in: Capsule())
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityLabel(String(localized: "Category", bundle: .module))
            .accessibilityValue(model.category.displayName)
            .accessibilityIdentifier("card-category-picker")
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s)
    }

    private var artworkRow: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack {
                Text("Artwork", bundle: .module)
                    .font(HaloTypography.meta.weight(.medium))
                    .foregroundStyle(HaloColor.textSecondary)
                Spacer(minLength: HaloSpacing.s)
                Text(model.artwork.displayName)
                    .font(HaloTypography.meta.weight(.semibold))
                    .foregroundStyle(HaloColor.textPrimary)
            }
            .padding(.horizontal, HaloSpacing.m)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.xs) {
                    ForEach(CardArtwork.allCases) { artwork in
                        Button {
                            HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) {
                                model.artwork = artwork
                            }
                        } label: {
                            CardArtworkSwatch(artwork: artwork, selected: model.artwork == artwork)
                        }
                        .buttonStyle(.haloPress)
                        .accessibilityLabel(artwork.displayName)
                        .accessibilityAddTraits(model.artwork == artwork ? [.isSelected] : [])
                        .accessibilityIdentifier("card-artwork-\(artwork.rawValue)")
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.xxs)
            }
        }
        .padding(.vertical, HaloSpacing.m)
    }

    private var emojiRow: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack {
                Text("Emoji", bundle: .module)
                    .font(HaloTypography.meta.weight(.medium))
                    .foregroundStyle(HaloColor.textSecondary)
                Spacer(minLength: HaloSpacing.s)
                if !model.emoji.isEmpty {
                    Button {
                        HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { model.emoji = "" }
                    } label: {
                        Text("Remove", bundle: .module)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textSecondary)
                            .padding(.horizontal, HaloSpacing.s)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -HaloSpacing.s)
                    .accessibilityIdentifier("card-emoji-clear")
                }
            }
            .padding(.horizontal, HaloSpacing.m)

            HStack(spacing: HaloSpacing.s) {
                TextField(String(localized: "Emoji", bundle: .module), text: $model.emoji)
                    .font(.title2)
                    .focused($focus, equals: .emoji)
                    .multilineTextAlignment(.center)
                    .frame(width: 48, height: 44)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                            .strokeBorder(
                                focus == .emoji ? HaloColor.accent : HaloColor.textSecondary.opacity(dark ? 0.24 : 0.16),
                                lineWidth: focus == .emoji ? 1.5 : 0.75
                            )
                    }
                    .accessibilityLabel(String(localized: "Emoji on the card", bundle: .module))
                    .accessibilityIdentifier("card-emoji-field")

                Rectangle()
                    .fill(HaloColor.textSecondary.opacity(dark ? 0.24 : 0.16))
                    .frame(width: 0.5, height: 26)
                    .accessibilityHidden(true)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HaloSpacing.xs) {
                        ForEach(CardDesignerViewModel.suggestedEmoji, id: \.self) { emoji in
                            let selected = model.emoji == emoji
                            Button {
                                HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { model.emoji = emoji }
                            } label: {
                                Text(emoji)
                                    .font(.title2)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        selected ? HaloColor.accent.opacity(dark ? 0.24 : 0.12) : HaloColor.bgSecondary.opacity(0.65),
                                        in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                    )
                                    .overlay {
                                        if selected {
                                            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                                .strokeBorder(
                                                    HaloColor.accent,
                                                    lineWidth: HaloAccessibility.strokeWidth(
                                                        base: 1.75,
                                                        contrast: contrast,
                                                        legibilityWeight: legibilityWeight
                                                    )
                                                )
                                        }
                                    }
                            }
                            .buttonStyle(.haloPress)
                            .accessibilityLabel(emoji)
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                        }
                    }
                    .padding(.vertical, HaloSpacing.xxs)
                }
            }
            .padding(.horizontal, HaloSpacing.m)
        }
        .padding(.vertical, HaloSpacing.m)
    }

    // MARK: - Details (Recipient & Expiry)

    private var details: some View {
        CardDesignerSectionCard(title: String(localized: "Details", bundle: .module)) {
            recipientRow
            CardDesignerInsetDivider(leadingInset: HaloSpacing.m + 28 + HaloSpacing.m)
            expiryRows
        }
    }

    @ViewBuilder
    private var recipientRow: some View {
        if model.picksRecipient, let people = model.context?.recipients {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: "person.2.fill", tone: .blue, size: 28)

                Text("Give to", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)

                Spacer(minLength: HaloSpacing.s)

                Menu {
                    Picker(
                        String(localized: "Give to", bundle: .module),
                        selection: Binding(get: { model.recipient }, set: { model.recipient = $0 })
                    ) {
                        Text("Choose someone", bundle: .module).tag(CardRecipient?.none)
                        ForEach(people) { person in Text(person.name).tag(Optional(person)) }
                    }
                } label: {
                    HStack(spacing: HaloSpacing.xs) {
                        Text(model.recipient?.name ?? String(localized: "Choose someone", bundle: .module))
                            .font(HaloTypography.meta.weight(.semibold))
                            .foregroundStyle(model.recipient == nil ? HaloColor.textSecondary : HaloColor.textPrimary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, HaloSpacing.s + 2)
                    .frame(minHeight: 36)
                    .background(HaloColor.bgSecondary, in: Capsule())
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityLabel(String(localized: "Give to", bundle: .module))
                .accessibilityValue(model.recipient?.name ?? String(localized: "Choose someone", bundle: .module))
                .accessibilityIdentifier("card-recipient-picker")
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s)
        } else if let recipient = model.recipient {
            HStack(spacing: HaloSpacing.m) {
                AvatarCircle(name: recipient.name, imageData: nil, size: 28, showsOuterFrame: false)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Give to", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                    Text(recipient.name)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: HaloSpacing.s)

                Text("Direct chat", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xxs + 1)
                    .background(HaloColor.bgSecondary, in: Capsule())
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s + 2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("card-recipient")
        } else if model.context != nil {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: "person.slash.fill", tone: .amber, size: 28)
                Text("There's nobody else in this chat to give a card to.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.m)
        } else {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: "person.fill", tone: .blue, size: 28)
                Text("Give to", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                Spacer(minLength: HaloSpacing.s)
                ProgressView()
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.m)
        }
    }

    private var expiryRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: "calendar.badge.clock", tone: .amber, size: 28)
                Toggle(
                    String(localized: "Expires", bundle: .module),
                    isOn: Binding(
                        get: { model.hasExpiry },
                        set: { next in
                            HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { model.hasExpiry = next }
                        }
                    )
                )
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .accessibilityIdentifier("card-expiry-toggle")
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.s + 2)

            if model.hasExpiry {
                CardDesignerInsetDivider(leadingInset: HaloSpacing.m + 28 + HaloSpacing.m)

                VStack(alignment: .leading, spacing: HaloSpacing.s) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: HaloSpacing.xs) {
                            ForEach(CardDesignerViewModel.ExpiryPreset.allCases) { preset in
                                let active = model.activeExpiryPreset == preset
                                let tone: FeatureIconTone = .amber
                                Button {
                                    HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) {
                                        model.apply(expiryPreset: preset)
                                    }
                                } label: {
                                    Text(CardDesignerStyle.label(for: preset))
                                        .font(HaloTypography.captionEmphasis)
                                        .foregroundStyle(
                                            active
                                                ? tone.foregroundColor(dark: dark, highContrast: contrast == .increased)
                                                : HaloColor.textPrimary
                                        )
                                        .padding(.horizontal, HaloSpacing.m)
                                        .frame(minHeight: 36)
                                        .background(
                                            active ? tone.backgroundColor(dark: dark) : HaloColor.bgSecondary,
                                            in: Capsule()
                                        )
                                        .overlay {
                                            if active {
                                                Capsule()
                                                    .strokeBorder(
                                                        tone.foregroundColor(dark: dark, highContrast: contrast == .increased)
                                                            .opacity(contrast == .increased ? 0.65 : 0.28),
                                                        lineWidth: contrast == .increased ? 1.25 : 1
                                                    )
                                            }
                                        }
                                }
                                .buttonStyle(.haloPress)
                                .frame(minHeight: 44)
                                .accessibilityAddTraits(active ? [.isSelected] : [])
                                .accessibilityIdentifier("card-expiry-preset-\(preset.id)")
                            }
                        }
                    }

                    DatePicker(
                        String(localized: "Last day", bundle: .module),
                        selection: $model.expiryDay,
                        in: model.expiryRange,
                        displayedComponents: .date
                    )
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .accessibilityIdentifier("card-expiry-picker")
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.s + 2)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Text(text)
            .font(HaloTypography.caption)
            .foregroundStyle(HaloColor.danger)
            .padding(.horizontal, HaloSpacing.xs)
    }
}
#endif
