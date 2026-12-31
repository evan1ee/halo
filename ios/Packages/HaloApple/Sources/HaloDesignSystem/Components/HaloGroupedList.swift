import SwiftUI

/// A grouped page of settings-like rows: the system's own grey page with white cards, or in the Paper look a white page with
/// pale blue cards. A row that sets its own background keeps it.
public struct HaloGroupedList<Content: View>: View {
    private let content: Content
    @Environment(\.haloPaper) private var paper

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        List { content.listRowBackground(paper ? HaloColor.paperCard : nil) }
            .modifier(PaperPageModifier())
    }
}

/// `HaloGroupedList` for pages whose rows are fields.
public struct HaloGroupedForm<Content: View>: View {
    private let content: Content
    @Environment(\.haloPaper) private var paper

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        Form { content.listRowBackground(paper ? HaloColor.paperCard : nil) }
            .modifier(PaperPageModifier())
    }
}

private struct PaperPageModifier: ViewModifier {
    @Environment(\.haloPaper) private var paper
    @Environment(\.isGlassColumn) private var isGlassColumn

    func body(content: Content) -> some View {
        if paper && isGlassColumn {
            // The card around the page is the surface. Navigation paints its own behind each page, and only the page can clear it.
            content
                .scrollContentBackground(.hidden)
                .containerBackground(.clear, for: .navigation)
        } else {
            content
                .scrollContentBackground(paper ? .hidden : .automatic)
                .background(paper ? HaloColor.bgPrimary : .clear)
        }
    }
}
