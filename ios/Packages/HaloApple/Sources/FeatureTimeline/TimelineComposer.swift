#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// The message composer: an attach button, the message field with the
/// emoji/sticker/GIF toggle inside it, and a send button once there is something to send.
///
/// While in-chat search is open (`search.isPresented`) the same place holds the search field instead (`RoomSearchInput`);
/// the draft, reply and edit stay in `TimelineViewModel` and come back when search closes.
///
/// It is independent of the panels: it only reads the input mode for its two toggle icons and sends events to the
/// `ComposerInputController` (focus changes, toggle taps). The panels are drawn by `TimelineView` under it.
struct Composer: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @Binding var choosingFile: Bool
    var search: RoomSearchViewModel?
    var onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)?
    var panelPopoverContent: (@MainActor (ComposerPanel) -> AnyView)?
    @FocusState private var focused: Bool
    @State private var sendTrigger = 0
    @State private var voiceHaptic = 0
    @State private var voice = VoiceRecorder()
    @State private var popoverPanel: ComposerPanel?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var usesPopover: Bool {
        panelPopoverContent != nil && ComposerPanelPresentation.style(
            regularWidth: horizontalSizeClass == .regular,
            keyboardOverlap: input.keyboardOverlap,
            isMac: ProcessInfo.processInfo.isiOSAppOnMac
        ) == .popover
    }

    private var hasAccessoryRows: Bool {
        !model.scheduling.messages.isEmpty || model.typingText != nil || !model.identityNotices.isEmpty || model.composer.sendError != nil || model.composer.isSendingImage || model.composer.isSendingVideo || model.composer.isSendingFile || model.composer.editing != nil
            || model.composer.replyingTo != nil || !model.composer.mentionSuggestions.isEmpty || !model.composer.customEmoticonSuggestions.isEmpty || !model.composer.emojiSuggestions.isEmpty || !model.composer.pendingPhotos.isEmpty || !model.composer.pendingVideos.isEmpty || !model.composer.pendingFiles.isEmpty
    }

    private var isSearching: Bool { search?.isPresented == true }

    var body: some View {
        // A ZStack, so the leaving and arriving bars share one place while they cross-fade.
        ZStack(alignment: .bottom) {
            if let search, search.isPresented {
                RoomSearchInput(model: search, input: input, onOpenThreadMessage: onOpenThreadMessage)
                    // No fade out: a leaving view stays where it was while the keyboard carries the message bar down.
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            } else {
                VStack(spacing: HaloSpacing.s) {
                    if hasAccessoryRows {
                        accessoryRows
                            .padding(HaloSpacing.s)
                            .haloComposerGlass(cornerRadius: HaloRadius.bubble, interactive: false)
                            .transition(HaloMotion.slide(from: .bottom, reduceMotion: reduceMotion))
                    }
                    inputRow
                }
                .transition(HaloMotion.fade)
            }
        }
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: isSearching)
        .padding(.horizontal, HaloSpacing.s)
        .padding(.top, HaloSpacing.xs)
        .padding(.bottom, HaloSpacing.s)
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: hasAccessoryRows)
        .haloFeedback(.send, trigger: sendTrigger)
        .haloFeedback(.reaction, trigger: voiceHaptic)
        .onChange(of: model.composer.replyingTo?.id) { _, id in
            if id != nil, !isSearching { focused = true }
        }
        .onChange(of: model.composer.editing) { _, id in
            if id != nil, !isSearching { focused = true }
        }
        // The message field leaving for the search field is not the keyboard going away: the search field reports its own focus.
        .onChange(of: focused) { _, isFocused in if !isSearching { input.fieldFocusChanged(isFocused) } }
        // While searching, the search field answers the controller's focus requests itself.
        .onChange(of: input.state.wantsFieldFocus) { _, wants in if !isSearching, focused != wants { focused = wants } }
        .onChange(of: isSearching) { _, searching in
            // Search takes the composer's place: an unfinished voice message can't stay recording out of sight.
            if searching {
                popoverPanel = nil
                if voice.isRecording { voice.cancel() }
            }
        }
        .onChange(of: usesPopover) { _, nowPopover in
            if !nowPopover { popoverPanel = nil }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.item]) { result in
            guard case .success(let url) = result else { return }
            Task { await Self.sendPickedFile(url, model: model) }
        }
    }

    // MARK: Input row

    /// Telegram's layout in Halo's look: paperclip · field (face/keyboard toggle inside) · one round button on the right —
    /// send once there is something to send, else the mic, or ↑ / ↓ to pull an open panel up to a tall sheet and back.
    /// Send sits outside the field so a long message keeps the field's width (founder: "right side … is empty").
    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: HaloSpacing.s) {
            let attachmentsActive = usesPopover ? popoverPanel == .attachments : input.state.panel == .attachments
            ComposerCircleButton(systemImage: attachmentsActive ? "keyboard" : "paperclip", label: String(localized: "Attach", bundle: .module)) {
                if usesPopover {
                    popoverPanel = popoverPanel == .attachments ? nil : .attachments
                } else {
                    input.toggle(.attachments)
                }
            }
                .foregroundStyle(attachmentsActive ? HaloColor.accent : HaloColor.textPrimary)
                .disabled(voice.isRecording)
                .opacity(voice.isRecording ? 0.35 : 1)
                .popover(
                    isPresented: Binding(
                        get: { usesPopover && popoverPanel == .attachments },
                        set: { if !$0, popoverPanel == .attachments { popoverPanel = nil } }
                    ),
                    arrowEdge: .bottom
                ) {
                    if let panelPopoverContent {
                        panelPopoverContent(.attachments)
                            .composerPopoverSize()
                    }
                }
                .accessibilityIdentifier("attachment-button")
                .accessibilityValue(attachmentsActive ? String(localized: "Open", bundle: .module) : "")

            HStack(alignment: .bottom, spacing: 0) {
                if voice.isRecording {
                    recordingField
                } else {
                    TextField(
                        String(localized: "Message", bundle: .module), text: Bindable(model.composer).draft,
                        prompt: Text("Message", bundle: .module).foregroundStyle(HaloColor.textSecondary),  // the system's grey is too pale on glass
                        axis: .vertical
                    )
                        .lineLimit(1...6)
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .padding(.vertical, 11)
                        .padding(.leading, HaloSpacing.l)
                        .accessibilityIdentifier("composer")
                        // A pasted image joins the pending photos; its placeholder never stays in the draft.
                        .background {
                            ComposerImagePaste { images in
                                guard model.canSendImages else { return }
                                Task { await model.attachPhotos(images.map { (data: $0, filename: "pasted") }) }
                            }
                            .allowsHitTesting(false)
                        }
                        .onChange(of: model.composer.draft) { _, draft in
                            if draft.contains(ComposerImagePaste.placeholder) {
                                model.composer.draft.removeAll { $0 == ComposerImagePaste.placeholder }
                            }
                        }
                        .onKeyPress(phases: .down) { press in
                            handleComposerKeyPress(press)
                        }
                    let expressionActive = usesPopover ? popoverPanel == .expression : input.state.showsKeyboardToggle(for: .expression)
                    Button {
                        if usesPopover {
                            popoverPanel = popoverPanel == .expression ? nil : .expression
                        } else {
                            input.toggle(.expression)
                        }
                    } label: {
                        ComposerGlyph(expressionActive ? "keyboard" : "face.smiling", font: HaloTypography.title)
                            .foregroundStyle(expressionActive ? HaloColor.accent : HaloColor.textSecondary)
                            .haloSymbolReplace(reduceMotion: reduceMotion)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    #if os(iOS)
                    .hoverEffect(.highlight)
                    #endif
                    .popover(
                        isPresented: Binding(
                            get: { usesPopover && popoverPanel == .expression },
                            set: { if !$0, popoverPanel == .expression { popoverPanel = nil } }
                        ),
                        arrowEdge: .bottom
                    ) {
                        if let panelPopoverContent {
                            panelPopoverContent(.expression)
                                .composerPopoverSize()
                        }
                    }
                    .accessibilityLabel(expressionActive ? String(localized: "Show keyboard", bundle: .module) : String(localized: "Emoji, stickers and GIFs", bundle: .module))
                    .accessibilityIdentifier("sticker-button")
                    .accessibilityShowsLargeContentViewer {
                        Label(
                            expressionActive
                                ? String(localized: "Show keyboard", bundle: .module)
                                : String(localized: "Emoji, stickers and GIFs", bundle: .module),
                            systemImage: expressionActive ? "keyboard" : "face.smiling"
                        )
                    }
                }
            }
            .frame(minHeight: 44)
            .haloComposerGlass(cornerRadius: 22, interactive: true)
            #if DEBUG
            .overlay(alignment: .topLeading) {
                if ComposerMotionTrace.isEnabled {
                    ComposerMotionTrace().frame(width: 1, height: 1)
                    ComposerMotionTrace(identifier: "timeline-trace", scrollViewIdentifier: "timeline").frame(width: 1, height: 1)
                }
            }
            #endif

            if voice.isRecording {
                ComposerCircleButton(systemImage: "arrow.up", label: String(localized: "Send voice message", bundle: .module), prominent: true) { sendVoice() }
                    .accessibilityIdentifier("voice-send-button")
                    .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
            } else if model.composer.canSend {
                sendButton
                .accessibilityIdentifier("send-button")
                .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
            } else {
                ComposerCircleButton(systemImage: trailingSymbol, label: trailingLabel) { trailingTapped() }
                    .haloSymbolReplace(reduceMotion: reduceMotion)
                    .accessibilityIdentifier(input.state.panel != nil ? "panel-expand-button" : "voice-button")
                    .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
            }
        }
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: model.composer.canSend)
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: voice.isRecording)
        .alert(String(localized: "Microphone access is off", bundle: .module), isPresented: Binding(get: { voice.phase == .denied }, set: { if !$0 { voice.dismissProblem() } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: {
            Text("To record voice messages, allow Halo to use the microphone in Settings.", bundle: .module)
        }
        .alert(String(localized: "Couldn't record voice message", bundle: .module), isPresented: Binding(get: { voice.phase == .failed }, set: { if !$0 { voice.dismissProblem() } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: {
            Text("Check your audio device and try again.", bundle: .module)
        }
    }

    /// Send; a long press offers to schedule where the server can.
    @ViewBuilder private var sendButton: some View {
        let isEditing = model.composer.editing != nil
        let symbol = isEditing ? "checkmark" : "paperplane.fill"
        let label = isEditing ? String(localized: "Save edit", bundle: .module) : String(localized: "Send", bundle: .module)
        if model.canSchedule {
            ComposerCircleMenu(systemImage: symbol, label: label, prominent: true, action: send) { ScheduleMenuItems(model: model) }
                .accessibilityAction(named: String(localized: "Schedule message", bundle: .module)) { model.scheduling.beginPicking() }
        } else {
            ComposerCircleButton(systemImage: symbol, label: label, prominent: true, action: send)
        }
    }

    private func send() {
        popoverPanel = nil
        sendTrigger += 1
        Task { await model.send() }
    }

    /// The right button: ↑ / ↓ while a panel is open, the mic otherwise.
    private var trailingSymbol: String {
        guard input.state.panel != nil else { return "mic" }
        return input.state.panelExpanded ? "chevron.down" : "chevron.up"
    }

    private var trailingLabel: String {
        guard input.state.panel != nil else { return String(localized: "Record voice message", bundle: .module) }
        return input.state.panelExpanded ? String(localized: "Shrink panel", bundle: .module) : String(localized: "Expand panel", bundle: .module)
    }

    private func trailingTapped() {
        if input.state.panel != nil {
            input.toggleExpanded()
        } else {
            model.mediaState.audioPlayer.stop()
            voiceHaptic += 1
            Task { await voice.start() }
        }
    }

    /// While recording, the field shows a pulsing red dot, time, live waveform levels, and Cancel.
    private var recordingField: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: "circle.fill")
                .font(.caption2)
                .foregroundStyle(HaloColor.danger)
                .haloSymbolPulse(reduceMotion: reduceMotion)
                .accessibilityHidden(true)
            Text(VoiceRecorder.clock(voice.elapsed))
                .font(HaloTypography.body.monospacedDigit())
                .foregroundStyle(HaloColor.textPrimary)
                .accessibilityLabel(String(localized: "Recording, \(VoiceRecorder.clock(voice.elapsed))", bundle: .module))
            HStack(spacing: 2) {
                let bars = Array(voice.recentLevels.suffix(12))
                ForEach(0..<12, id: \.self) { index in
                    let sample = index < bars.count ? bars[index] : 0.12
                    Capsule()
                        .fill(HaloColor.danger.opacity(index < bars.count ? 0.9 : 0.25))
                        .frame(width: 3, height: max(4, CGFloat(sample) * 20))
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            Button(String(localized: "Cancel", bundle: .module)) {
                voiceHaptic += 1
                voice.cancel()
            }
                .font(HaloTypography.bodyEmphasis)
                .foregroundStyle(HaloColor.danger)
                .frame(minHeight: 44)
                .contentShape(.rect)
                .accessibilityIdentifier("voice-cancel-button")
        }
        .padding(.horizontal, HaloSpacing.m)
        .frame(minHeight: 44)
    }

    private func sendVoice() {
        guard let recording = voice.finish() else { return }
        sendTrigger += 1
        Task { await model.sendVoice(data: recording.data, duration: recording.duration, waveform: recording.waveform) }
    }

    // MARK: Accessory rows (typing, errors, edit/reply, suggestions, pending photos)

    @ViewBuilder private var accessoryRows: some View {
        VStack(spacing: HaloSpacing.xs) {
            if !model.scheduling.messages.isEmpty { ScheduledMessagesLine(model: model.scheduling) }
            if let typing = model.typingText {
                Text(typing).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(model.identityNotices) { notice in
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    Label(notice.text, systemImage: notice.isSerious ? "exclamationmark.shield.fill" : "exclamationmark.shield")
                        .font(HaloTypography.caption)
                        .foregroundStyle(notice.isSerious ? HaloColor.danger : HaloColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(notice.actionTitle) { Task { await model.acceptIdentity(of: notice.user) } }
                        .font(HaloTypography.caption)
                        .accessibilityIdentifier("identity-accept-button")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("identity-notice")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let error = model.composer.sendError {
                HStack(spacing: HaloSpacing.s) {
                    Text(error).font(HaloTypography.caption).foregroundStyle(HaloColor.danger)
                    Spacer()
                    Button { model.composer.dismissSendError() } label: {
                        Image(systemName: "xmark")
                            .font(HaloTypography.caption)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                        .padding(-HaloSpacing.s)
                        .buttonStyle(.plain)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityLabel(String(localized: "Dismiss", bundle: .module))
                }
            }
            if model.composer.isSendingImage { ProgressView(String(localized: "Sending photo…", bundle: .module)).font(HaloTypography.caption) }
            if model.composer.isSendingVideo { ProgressView(String(localized: "Preparing video…", bundle: .module)).font(HaloTypography.caption) }
            if model.composer.isSendingFile { ProgressView(String(localized: "Sending file…", bundle: .module)).font(HaloTypography.caption) }
            if model.composer.editing != nil {
                HStack {
                    Label(String(localized: "Editing message", bundle: .module), systemImage: "pencil").font(HaloTypography.caption)
                    Spacer()
                    Button(String(localized: "Cancel", bundle: .module)) { model.composer.cancelEdit() }
                        .font(HaloTypography.captionEmphasis)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                        .padding(-HaloSpacing.s)
                }
            }
            if let target = model.composer.replyingTo {
                HStack(spacing: HaloSpacing.s) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(HaloColor.accent)
                        .frame(width: 3, height: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(String(localized: "Replying to \(target.sender ?? String(localized: "message", bundle: .module))", bundle: .module))
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.accent)
                            .lineLimit(1)
                        if !target.text.isEmpty {
                            Text(target.text)
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button { model.composer.cancelReply() } label: {
                        Image(systemName: "xmark")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .padding(-HaloSpacing.s)
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Cancel reply", bundle: .module))
                }
            }
            if !model.composer.mentionSuggestions.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.composer.mentionSuggestions) { member in
                            Button { model.composer.pickMention(member) } label: {
                                HStack {
                                    Text(member.mentionName).lineLimit(1)
                                    Spacer()
                                    Text(member.user.rawValue).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
                                }
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.haloPressRow)
                            .accessibilityIdentifier("mention-suggestion")
                        }
                    }
                }
                .frame(maxHeight: 200)
            }
            if !model.composer.customEmoticonSuggestions.isEmpty || !model.composer.emojiSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: HaloSpacing.s) {
                        ForEach(model.composer.customEmoticonSuggestions) { emoticon in
                            Button { model.composer.pickCustomEmoticon(emoticon) } label: {
                                HStack(spacing: HaloSpacing.xs) {
                                    InlineEmoticonView(
                                        shortcode: emoticon.token,
                                        mxcURL: emoticon.mxcURL,
                                        size: 20,
                                        load: { mxc in await model.emoticonData(for: mxc) }
                                    )
                                    Text(emoticon.token).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                                }
                                .padding(.horizontal, HaloSpacing.s).padding(.vertical, HaloSpacing.xs)
                                .background(HaloColor.textSecondary.opacity(0.15), in: .capsule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("custom-emoticon-suggestion")
                        }
                        ForEach(model.composer.emojiSuggestions) { entry in
                            Button { model.composer.pickEmojiSuggestion(entry) } label: {
                                HStack(spacing: HaloSpacing.xs) {
                                    Text(entry.emoji)
                                    Text(":\(entry.shortcode):").font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                                }
                                .padding(.horizontal, HaloSpacing.s).padding(.vertical, HaloSpacing.xs)
                                .background(HaloColor.textSecondary.opacity(0.15), in: .capsule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("emoji-suggestion")
                        }
                    }
                }
            }
            if !model.composer.pendingPhotos.isEmpty { pendingPhotoStrip }
            if !model.composer.pendingVideos.isEmpty { pendingVideoStrip }
            if !model.composer.pendingFiles.isEmpty { pendingFileStrip }
        }
    }

    private func handleComposerKeyPress(_ press: KeyPress) -> KeyPress.Result {
        guard horizontalSizeClass == .regular || ProcessInfo.processInfo.isiOSAppOnMac else { return .ignored }
        if press.key == .return && !press.modifiers.contains(.shift) && !press.modifiers.contains(.option) {
            if let firstMention = model.composer.mentionSuggestions.first {
                model.composer.pickMention(firstMention)
                return .handled
            }
            if let firstCustom = model.composer.customEmoticonSuggestions.first {
                model.composer.pickCustomEmoticon(firstCustom)
                return .handled
            }
            if let firstEmoji = model.composer.emojiSuggestions.first {
                model.composer.pickEmojiSuggestion(firstEmoji)
                return .handled
            }
            if model.composer.canSend {
                popoverPanel = nil
                sendTrigger += 1
                Task { await model.send() }
                return .handled
            }
            return .ignored
        }
        if press.key == .upArrow && model.composer.draft.isEmpty && model.composer.editing == nil {
            return model.beginEditLastOwnMessage() ? .handled : .ignored
        }
        if press.key == .escape {
            if popoverPanel != nil { popoverPanel = nil; return .handled }
            if model.composer.editing != nil { model.composer.cancelEdit(); return .handled }
            if model.composer.replyingTo != nil { model.composer.cancelReply(); return .handled }
            if input.state.panel != nil { input.dismiss(); return .handled }
        }
        return .ignored
    }

    private var pendingFileStrip: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(Array(model.composer.pendingFiles.enumerated()), id: \.offset) { index, file in
                        HStack(spacing: HaloSpacing.xs) {
                            Image(systemName: "doc.fill")
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.accent)
                            Text(file.filename)
                                .font(HaloTypography.captionEmphasis)
                                .foregroundStyle(HaloColor.textPrimary)
                                .lineLimit(1)
                            Button { model.composer.removePendingFile(at: index) } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(HaloTypography.caption)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(String(localized: "Remove file", bundle: .module))
                            .accessibilityIdentifier("remove-file")
                        }
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, 6)
                        .background(HaloSurfaceFill(), in: .capsule)
                    }
                }
                .padding(.horizontal, HaloSpacing.xs)
            }
            Text(model.composer.pendingFiles.count == 1
                 ? String(localized: "File ready to send.", bundle: .module)
                 : String(localized: "\(model.composer.pendingFiles.count) files ready to send.", bundle: .module))
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private var pendingVideoStrip: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(Array(model.composer.pendingVideos.enumerated()), id: \.offset) { index, video in
                        ZStack(alignment: .topTrailing) {
                            ZStack(alignment: .bottomTrailing) {
                                #if canImport(UIKit)
                                if let thumb = video.thumbnail {
                                    DecodedImage(thumb.data, maxPixel: ImagePipeline.Size.listRow) { image in
                                        image.resizable().scaledToFill()
                                            .frame(width: 56, height: 56)
                                            .clipShape(.rect(cornerRadius: HaloRadius.small, style: .continuous))
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                                            .fill(HaloColor.mediaBackdrop)
                                            .frame(width: 56, height: 56)
                                    }
                                } else {
                                    RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                                        .fill(HaloColor.mediaBackdrop)
                                        .frame(width: 56, height: 56)
                                        .overlay {
                                            Image(systemName: "video.fill")
                                                .foregroundStyle(HaloColor.mediaOverlayForeground)
                                        }
                                }
                                #endif
                                if let duration = video.duration, duration > 0 {
                                    Text(AudioPlaybackMath.formatTime(duration))
                                        .font(HaloTypography.caption.monospacedDigit())
                                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                                        .padding(.horizontal, HaloSpacing.xxs)
                                        .background(HaloColor.mediaOverlayBackground, in: .capsule)
                                        .padding(2)
                                }
                            }
                            Button { model.composer.removePendingVideo(at: index) } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(HaloTypography.caption)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(HaloColor.mediaOverlayForeground, HaloColor.mediaOverlayBackground)
                                    .frame(minWidth: 44, minHeight: 44, alignment: .topTrailing)
                                    .contentShape(.rect)
                            }
                            .offset(x: 6, y: -6)
                            .accessibilityLabel(String(localized: "Remove video", bundle: .module))
                            .accessibilityIdentifier("remove-video")
                        }
                        .padding(.top, HaloSpacing.xs)
                    }
                }
                .padding(.horizontal, HaloSpacing.xs)
            }
            Text(model.composer.pendingVideos.count == 1
                 ? String(localized: "Video ready. Add a caption below, or send as is.", bundle: .module)
                 : String(localized: "\(model.composer.pendingVideos.count) videos ready. Add a caption below, or send as is.", bundle: .module))
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        }
    }

    private var pendingPhotoStrip: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: HaloSpacing.s) {
                    ForEach(Array(model.composer.pendingPhotos.enumerated()), id: \.offset) { index, photo in
                        ZStack(alignment: .topTrailing) {
                            #if canImport(UIKit)
                            DecodedImage(photo.data, maxPixel: ImagePipeline.Size.listRow) { image in
                                image.resizable().scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(.rect(cornerRadius: HaloRadius.small, style: .continuous))
                            } placeholder: { Color.clear.frame(width: 56, height: 56) }
                            #endif
                            Button { model.composer.removePendingPhoto(at: index) } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(HaloTypography.caption)
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(HaloColor.mediaOverlayForeground, HaloColor.mediaOverlayBackground)
                                    .frame(minWidth: 44, minHeight: 44, alignment: .topTrailing)
                                    .contentShape(.rect)
                            }
                            .offset(x: 6, y: -6)
                            .accessibilityLabel(String(localized: "Remove photo", bundle: .module))
                            .accessibilityIdentifier("remove-photo")
                        }
                        .padding(.top, HaloSpacing.xs)
                    }
                }
                .padding(.horizontal, HaloSpacing.xs)
            }
            Text(model.composer.pendingPhotos.count == 1
                 ? String(localized: "Photo ready. Add a caption below, or send as is.", bundle: .module)
                 : String(localized: "\(model.composer.pendingPhotos.count) photos ready. Add a caption below, or send as is.", bundle: .module))
                .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
        }
    }

    /// Reads a file picked in Files (inside its security scope, size checked before reading). Videos are staged
    /// from disk so the user can add a caption and send a poster thumbnail; other files send as is.
    static func sendPickedFile(_ url: URL, model: TimelineViewModel) async {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= OutgoingFile.maximumBytes else { model.composer.reportFileTooLarge(); return }
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .movie) == true, model.canSendVideos {
            await model.attachVideo(
                fileURL: url, filename: url.lastPathComponent,
                mimeType: type?.preferredMIMEType ?? "video/mp4")
            return
        }
        guard let data = try? Data(contentsOf: url) else { model.composer.reportFileUnreadable(); return }
        await model.attachFile(data: data, filename: url.lastPathComponent, mimeType: type?.preferredMIMEType ?? "application/octet-stream")
    }
}

extension View {
    /// The size of the composer's panels in their iPad and Mac popover.
    ///
    /// The height gives way when the popover is offered less, as above the keyboard while searching emoji: at a fixed height
    /// the search field and the tabs were cut off. The keyboard's inset is ignored because the popover already moves clear of
    /// the keyboard, so adding it again left the content in the upper half of an oversized popover.
    func composerPopoverSize() -> some View {
        frame(width: HaloLayout.composerPopoverWidth)
            .frame(idealHeight: HaloLayout.composerPopoverHeight, maxHeight: HaloLayout.composerPopoverHeight)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .presentationCompactAdaptation(.none)
            .modifier(PaperPopoverModifier())
    }
}

/// On paper the panel is a white sheet: the system's popover glass is grey there. Over a chat's picture it stays glass.
private struct PaperPopoverModifier: ViewModifier {
    @Environment(\.haloPaper) private var paper
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    func body(content: Content) -> some View {
        if paper && !hasBackdrop {
            content.presentationBackground(HaloColor.bgElevated)
        } else {
            content
        }
    }
}
#endif
