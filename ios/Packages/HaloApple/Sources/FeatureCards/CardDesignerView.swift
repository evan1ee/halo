#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The Card Designer (CARDS FR-C1): a live preview of the card on top, then the gallery, the words, the look, the recipient and
/// an optional expiry. Presented as a sheet over a chat; `onClose` dismisses it (after Send, or Cancel).
public struct CardDesignerView: View {
    @Bindable var model: CardDesignerViewModel
    let onClose: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focus: Field?

    private enum Field { case title, description, emoji }

    public init(model: CardDesignerViewModel, onClose: @escaping @MainActor () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    HaloCardFace(model.preview)
                        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.preview)
                    if model.isEncryptionNoticeShown { encryptionNotice }
                    gallery
                    words
                    look
                    recipient
                    expiry
                    if let error = model.error {
                        Text(error)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                            .accessibilityIdentifier("card-designer-error")
                    }
                }
                .padding(HaloSpacing.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(HaloColor.bgPrimary)
            .navigationTitle(String(localized: "New card", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module), action: onClose)
                        .accessibilityIdentifier("card-cancel-button")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { if await model.send() { onClose() } }
                    } label: {
                        if model.isSending { ProgressView() } else { Text("Send", bundle: .module) }
                    }
                    .disabled(!model.canSend)
                    .accessibilityIdentifier("card-send-button")
                }
            }
            .task { await model.load() }
        }
        .accessibilityIdentifier("card-designer")
    }

    // MARK: Sections

    private var encryptionNotice: some View {
        Label {
            Text("This chat isn't encrypted, so the card can be read by the server.", bundle: .module)
                .font(HaloTypography.caption)
        } icon: {
            Image(systemName: "lock.open").accessibilityHidden(true)
        }
        .foregroundStyle(HaloColor.textSecondary)
        .padding(HaloSpacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .accessibilityIdentifier("card-unencrypted-notice")
    }

    private var gallery: some View {
        section(String(localized: "Start from", bundle: .module)) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(model.templates) { template in
                        Button { model.select(template) } label: { templateTile(template) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(template.localizedTitle)
                            .accessibilityAddTraits(model.selectedTemplate == template ? [.isSelected] : [])
                            .accessibilityIdentifier("card-template-\(template.id)")
                    }
                }
                .padding(.vertical, HaloSpacing.xs)
            }
            .scrollClipDisabled()
        }
    }

    private func templateTile(_ template: CardTemplate) -> some View {
        let selected = model.selectedTemplate == template
        return VStack(spacing: HaloSpacing.xs) {
            ZStack {
                CardArtworkView(template.artwork)
                Text(template.emoji).font(.title)
            }
            .frame(width: 92, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                    .strokeBorder(selected ? HaloColor.accent : .clear, lineWidth: 3)
            }
            Text(template.localizedTitle)
                .font(HaloTypography.caption)
                .foregroundStyle(selected ? HaloColor.textPrimary : HaloColor.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 92)
        }
    }

    private var words: some View {
        section(String(localized: "Your promise", bundle: .module)) {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                field {
                    TextField(String(localized: "Title", bundle: .module), text: $model.title)
                        .focused($focus, equals: .title)
                        .submitLabel(.next)
                        .onSubmit { focus = .description }
                        .accessibilityIdentifier("card-title-field")
                }
                if let message = model.titleMessage { warning(message) }
                field {
                    TextField(String(localized: "Description (optional)", bundle: .module), text: $model.cardDescription, axis: .vertical)
                        .lineLimit(2...5)
                        .focused($focus, equals: .description)
                        .accessibilityIdentifier("card-description-field")
                }
                if let message = model.descriptionMessage { warning(message) }
            }
        }
    }

    private var look: some View {
        section(String(localized: "Look", bundle: .module)) {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                HStack {
                    Text("Category", bundle: .module).font(HaloTypography.body)
                    Spacer()
                    Picker(String(localized: "Category", bundle: .module), selection: Binding(get: { model.category }, set: { model.choose(category: $0) })) {
                        ForEach(CardModule.Category.allCases, id: \.rawValue) { category in
                            Label(category.displayName, systemImage: category.symbolName).tag(category)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("card-category-picker")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HaloSpacing.s) {
                        ForEach(CardArtwork.allCases) { artwork in
                            Button { model.artwork = artwork } label: {
                                CardArtworkView(artwork)
                                    .frame(width: 44, height: 44)
                                    .clipShape(Circle())
                                    .overlay { Circle().strokeBorder(model.artwork == artwork ? HaloColor.accent : HaloColor.textSecondary.opacity(0.3), lineWidth: model.artwork == artwork ? 3 : 1) }
                                    .padding(2)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(artwork.displayName)
                            .accessibilityAddTraits(model.artwork == artwork ? [.isSelected] : [])
                            .accessibilityIdentifier("card-artwork-\(artwork.rawValue)")
                        }
                    }
                }
                HStack(spacing: HaloSpacing.s) {
                    TextField(String(localized: "Emoji", bundle: .module), text: $model.emoji)
                        .focused($focus, equals: .emoji)
                        .multilineTextAlignment(.center)
                        .frame(width: 56)
                        .padding(.vertical, HaloSpacing.xs)
                        .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .accessibilityLabel(String(localized: "Emoji on the card", bundle: .module))
                        .accessibilityIdentifier("card-emoji-field")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: HaloSpacing.xs) {
                            ForEach(CardDesignerViewModel.suggestedEmoji, id: \.self) { emoji in
                                Button(emoji) { model.emoji = emoji }
                                    .font(.title2)
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(emoji)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var recipient: some View {
        section(String(localized: "Give to", bundle: .module)) {
            if model.picksRecipient, let people = model.context?.recipients {
                Picker(String(localized: "Give to", bundle: .module), selection: Binding(get: { model.recipient }, set: { model.recipient = $0 })) {
                    Text("Choose someone", bundle: .module).tag(CardRecipient?.none)
                    ForEach(people) { person in Text(person.name).tag(Optional(person)) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("card-recipient-picker")
            } else if let recipient = model.recipient {
                Label(recipient.name, systemImage: "person.crop.circle")
                    .accessibilityIdentifier("card-recipient")
            } else if model.context != nil {
                Text("There's nobody else in this chat to give a card to.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            } else {
                ProgressView()
            }
        }
    }

    private var expiry: some View {
        section(String(localized: "Expiry", bundle: .module)) {
            Toggle(String(localized: "Expires", bundle: .module), isOn: $model.hasExpiry)
                .accessibilityIdentifier("card-expiry-toggle")
            if model.hasExpiry {
                DatePicker(String(localized: "Last day", bundle: .module), selection: $model.expiryDay, in: model.expiryRange, displayedComponents: .date)
                    .accessibilityIdentifier("card-expiry-picker")
            }
        }
    }

    // MARK: Pieces

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text(title.uppercased())
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func field(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(HaloSpacing.m)
            .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
    }

    private func warning(_ text: String) -> some View {
        Text(text).font(HaloTypography.caption).foregroundStyle(HaloColor.danger)
    }
}
#endif
