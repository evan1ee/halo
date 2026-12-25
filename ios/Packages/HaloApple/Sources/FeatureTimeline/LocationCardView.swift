#if canImport(SwiftUI) && canImport(UIKit) && canImport(MapKit)
import HaloDesignSystem
import MapKit
import SwiftUI

/// Renders a shared `m.location` message as a compact static MapKit snapshot card with a centered pin and Apple Maps deep link.
struct LocationCardView<Footer: View>: View {
    let location: TimelineRow.Location
    let isOwn: Bool
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let footer: Footer

    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var snapshot: UIImage?

    private let mapAspectRatio: CGFloat = 240.0 / 136.0
    private let snapshotSize = CGSize(width: 340, height: 193)

    init(
        location: TimelineRow.Location,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        showsFooter: Bool = false,
        @ViewBuilder footer: () -> Footer
    ) {
        self.location = location
        self.isOwn = isOwn
        self.bubbleCorners = bubbleCorners
        self.senderName = senderName
        self.showsFooter = showsFooter
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if let url = location.mapsURL {
                    openURL(url)
                }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HaloColor.bgSecondary
                        .aspectRatio(mapAspectRatio, contentMode: .fit)
                        .overlay {
                            if let snapshot {
                                Image(uiImage: snapshot)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Image(systemName: "map")
                                    .font(.title2)
                                    .foregroundStyle(HaloColor.textSecondary)
                            }
                        }
                        .overlay {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(HaloColor.onAccent, HaloColor.danger)
                                .shadow(color: HaloColor.mediaBackdrop.opacity(0.25), radius: 3, y: 2)
                        }
                        .overlay(alignment: .topLeading) {
                            if let senderName {
                                MediaCornerSenderPill(name: senderName)
                                    .padding(HaloSpacing.s)
                            }
                        }
                        .clipped()

                    HStack(spacing: HaloSpacing.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(location.title)
                                .font(HaloTypography.headline)
                                .foregroundStyle(HaloColor.textPrimary)
                                .lineLimit(1)
                            Text(location.subtitle)
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: HaloSpacing.xs)
                        Image(systemName: "arrow.up.right.circle.fill")
                            .font(.title3)
                            .foregroundStyle(HaloColor.accent)
                    }
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.top, HaloSpacing.s)
                    .padding(.bottom, showsFooter ? HaloSpacing.xxs : HaloSpacing.s)
                }
                .contentShape(.rect)
            }
            .buttonStyle(ScrollFriendlyTapButtonStyle())
            .accessibilityLabel("\(location.title), \(location.subtitle)")
            .accessibilityHint(String(localized: "Opens in Apple Maps", bundle: .module))

            if showsFooter {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    footer
                }
                .padding(.horizontal, HaloSpacing.s)
                .padding(.bottom, 7)
            }
        }
        .frame(maxWidth: horizontalSizeClass == .regular ? 320 : .infinity)
        .background(HaloBubbleFill(isOwn: isOwn))
        .clipShape(bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .task(id: snapshotCacheKey) {
            if let cached = LocationSnapshotCache.shared.image(forKey: snapshotCacheKey) {
                snapshot = cached
                return
            }
            snapshot = await renderSnapshot()
            if let snapshot {
                LocationSnapshotCache.shared.store(snapshot, forKey: snapshotCacheKey)
            }
        }
    }

    private var snapshotCacheKey: String {
        let mode = colorScheme == .dark ? "dark" : "light"
        return String(format: "%.5f,%.5f:%@", location.latitude, location.longitude, mode)
    }

    private func renderSnapshot() async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude),
            latitudinalMeters: 600,
            longitudinalMeters: 600
        )
        options.size = snapshotSize
        options.traitCollection = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        let snapshotter = MKMapSnapshotter(options: options)
        return try? await snapshotter.start().image  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }
}

@MainActor
private final class LocationSnapshotCache {
    static let shared = LocationSnapshotCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 40
    }

    func image(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: UIImage, forKey key: String) {
        cache.setObject(image, forKey: key as NSString)
    }
}

extension LocationCardView where Footer == EmptyView {
    init(
        location: TimelineRow.Location,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil
    ) {
        self.init(
            location: location,
            isOwn: isOwn,
            bubbleCorners: bubbleCorners,
            senderName: senderName,
            showsFooter: false
        ) { EmptyView() }
    }
}
#endif
