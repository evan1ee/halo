import Foundation
import Observation

/// The place under the pin of the attachment panel's map, and its name.
///
/// There is no place until the person moves the map themselves: the map opens wherever the system puts it (a whole country
/// without location access), and one tap would have sent that spot to the chat.
@MainActor @Observable
final class PinnedPlaceModel {
    struct Coordinate: Equatable, Sendable {
        let latitude: Double
        let longitude: Double
    }

    private(set) var coordinate: Coordinate?
    /// What Apple Maps calls the place; `nil` while looking it up or when it has no name.
    private(set) var name: String?

    private let lookUp: @Sendable (Coordinate) async -> String?
    @ObservationIgnored private var naming: Task<Void, Never>?

    init(lookUp: @escaping @Sendable (Coordinate) async -> String?) { self.lookUp = lookUp }

    isolated deinit { naming?.cancel() }

    /// The map came to rest. `byUser` is false when it moved by itself, e.g. to follow the person's own position.
    func mapRested(at new: Coordinate, byUser: Bool) {
        guard byUser else {
            naming?.cancel()
            coordinate = nil
            name = nil
            return
        }
        guard new != coordinate else { return }
        coordinate = new
        name = nil  // the last place's name must never stand on the button for this one
        naming?.cancel()
        naming = Task { [weak self, lookUp] in
            let found = await lookUp(new)
            guard !Task.isCancelled, let self, coordinate == new else { return }
            name = found
        }
    }

    /// Waits for the lookup under way (tests).
    func settled() async { await naming?.value }
}
