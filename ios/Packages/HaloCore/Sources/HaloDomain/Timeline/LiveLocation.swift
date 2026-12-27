import Foundation
import HaloFoundation

/// Supported durations for sharing a live location beacon (`org.matrix.msc3672.beacon_info`).
public enum LiveLocationDuration: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case fifteenMinutes = 15
    case oneHour = 60
    case eightHours = 480

    public var id: Int { rawValue }
    public var durationMillis: UInt64 { UInt64(rawValue) * 60_000 }
    public var durationSeconds: TimeInterval { TimeInterval(rawValue * 60) }
}

/// One location update emitted inside a live location share (`org.matrix.msc3672.beacon`).
public struct LiveLocationPoint: Sendable, Equatable {
    public let geoURI: String
    public let timestamp: Date
    public let description: String?

    public init(geoURI: String, timestamp: Date, description: String? = nil) {
        self.geoURI = geoURI
        self.timestamp = timestamp
        self.description = description
    }
}

/// Aggregated state of a room member's live location share (`beacon_info` + latest `beacon`).
public struct LiveLocationDetails: Sendable, Equatable {
    public let isLive: Bool
    public let startedAt: Date
    public let timeoutMillis: UInt64
    public let description: String?
    public let latestPoint: LiveLocationPoint?
    public let updateCount: Int

    public init(
        isLive: Bool,
        startedAt: Date,
        timeoutMillis: UInt64,
        description: String? = nil,
        latestPoint: LiveLocationPoint? = nil,
        updateCount: Int = 0
    ) {
        self.isLive = isLive
        self.startedAt = startedAt
        self.timeoutMillis = timeoutMillis
        self.description = description
        self.latestPoint = latestPoint
        self.updateCount = updateCount
    }

    public var expiresAt: Date {
        startedAt.addingTimeInterval(TimeInterval(timeoutMillis) / 1_000)
    }

    public func isActive(at now: Date) -> Bool {
        isLive && now < expiresAt
    }
}

public struct LiveLocationCoordinate: Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Throttling and countdown rules for foreground live location sharing.
public enum LiveLocationSharePolicy {
    public static let minimumUpdateIntervalSeconds: TimeInterval = 15
    public static let heartbeatIntervalSeconds: TimeInterval = 60
    public static let minimumMovementMeters: Double = 15

    /// Great-circle distance between two coordinates in metres (Haversine formula).
    public static func distanceMeters(from start: LiveLocationCoordinate, to end: LiveLocationCoordinate) -> Double {
        let earthRadius = 6_371_000.0
        let lat1 = start.latitude * .pi / 180
        let lat2 = end.latitude * .pi / 180
        let dLat = (end.latitude - start.latitude) * .pi / 180
        let dLon = (end.longitude - start.longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(max(0, 1 - a)))
        return earthRadius * c
    }

    /// True when the next fix should be published: first fix, stationary heartbeat, or enough time + movement.
    public static func shouldPublishUpdate(
        lastSentAt: Date?,
        lastCoordinate: LiveLocationCoordinate?,
        nextCoordinate: LiveLocationCoordinate,
        now: Date
    ) -> Bool {
        guard let lastSentAt, let lastCoordinate else { return true }
        let elapsed = now.timeIntervalSince(lastSentAt)
        if elapsed >= heartbeatIntervalSeconds { return true }
        guard elapsed >= minimumUpdateIntervalSeconds else { return false }
        return distanceMeters(from: lastCoordinate, to: nextCoordinate) >= minimumMovementMeters
    }

    public static func remainingMinutes(until expiresAt: Date, from now: Date) -> Int {
        max(0, Int(ceil(expiresAt.timeIntervalSince(now) / 60)))
    }
}
