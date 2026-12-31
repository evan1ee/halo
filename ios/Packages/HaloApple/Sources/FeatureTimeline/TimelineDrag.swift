#if canImport(SwiftUI)
import Foundation
import HaloDesignSystem
import HaloDomain
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Extracts draggable payloads from a timeline row (iPad drag and drop out of a conversation). Pure.
enum TimelineDragExtractor {
    /// Returns the plain text to drag from a row, or `nil` for non-text / system rows.
    static func text(for row: TimelineRow) -> String? {
        switch row.style {
        case .message, .ownMessage, .notice, .emote:
            break
        case .placeholder, .state, .divider, .marker:
            return nil
        }
        guard row.file == nil, !row.isSticker else { return nil }
        guard let body = row.source?.body ?? (row.showsText ? row.text : nil) else { return nil }
        return body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : body
    }

    static func allowsPhotoDrag(isSticker: Bool, hasImageData: Bool) -> Bool {
        !isSticker && hasImageData
    }

    static func allowsFileDrag(size: Int?) -> Bool {
        guard let size else { return true }
        return size <= TimelineMediaModel.openSizeLimit
    }
}

/// Transfers a downloaded timeline file attachment out of Halo (to Files, Mail, Notes, or another Halo window).
struct DraggedTimelineFile: Transferable, Sendable {
    let filename: String
    let load: @Sendable () async throws -> URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { item in
            let url = try await item.load()
            return SentTransferredFile(url, allowAccessingOriginalFile: false)
        }
    }
}

/// Lets a message's text be dragged out where the row has any.
struct OptionalTextDragModifier: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text {
            content.haloDraggable(cornerRadius: HaloRadius.bubble) { text }
        } else {
            content
        }
    }
}

#if canImport(UIKit)
/// Lets a loaded photo be dragged out. It goes around the photo's box: the picture in it is larger than what shows of it.
struct OptionalPhotoDragModifier: ViewModifier {
    let data: Data?

    func body(content: Content) -> some View {
        if let data {
            content.haloDraggable(cornerRadius: HaloRadius.bubble) {
                Image(uiImage: UIImage(data: data) ?? UIImage()) // decode: only when a drag starts, never while drawing
            }
        } else {
            content
        }
    }
}
#endif
#endif
