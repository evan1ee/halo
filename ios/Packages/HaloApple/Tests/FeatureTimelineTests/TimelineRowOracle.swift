import Foundation
import HaloDomain
@testable import FeatureTimeline

/// The rules of `TimelineViewModel.buildRows`, each written on its own: what its single pass must give.
@MainActor
enum TimelineRowOracle {
    /// Marks a message that directly follows the same person's previous message (no divider or other row between, within
    /// `runGap`), so the view shows the name and picture once per group and the time once, under its last message.
    static func groupingRuns(_ rows: [TimelineRow], items: [TimelineItem]) -> [TimelineRow] {
        var result = rows
        let isMessage: (TimelineRow) -> Bool = { $0.style == .message || $0.style == .ownMessage || $0.style == .placeholder }
        for index in result.indices.dropFirst() where isMessage(result[index]) && result[index - 1].style == result[index].style {
            guard case .event(let event) = items[index].content, case .event(let previous) = items[index - 1].content,
                  let sender = event.sender, sender == previous.sender,
                  event.timestamp.timeIntervalSince(previous.timestamp) < TimelineViewModel.runGap else { continue }
            result[index].continuesRun = true
            result[index - 1].endsRun = false
        }
        return result
    }

    /// Unnamed room-setting changes (creation, power levels, join rules …) show once per stretch of room events.
    /// Membership changes in between stay visible and don't start a new stretch,
    /// so a new room's setup reads "The room was updated", then who joined, instead of repeating the line.
    static func collapsingStateRuns(_ rows: [TimelineRow], items: [TimelineItem]) -> [TimelineRow] {
        var result: [TimelineRow] = []
        var stretchHasSettings = false
        for (row, item) in zip(rows, items) {
            let isSettings: Bool = { if case .event(let e) = item.content, e.kind == .otherState { true } else { false } }()
            let isRoomEvent: Bool = { if case .event(let e) = item.content, case .membership = e.kind { true } else { isSettings } }()
            if !isRoomEvent { stretchHasSettings = false }
            if isSettings {
                if stretchHasSettings { continue }
                stretchHasSettings = true
            }
            result.append(row)
        }
        return result
    }

    /// Shows inline read-receipt indicators only on the latest conversation message.
    static func markingLatestReadStatus(_ rows: [TimelineRow]) -> [TimelineRow] {
        var result = rows
        let latestIndex = result.lastIndex(where: { [.message, .ownMessage, .notice, .emote].contains($0.style) })
        for index in result.indices {
            result[index].showsReadStatus = (index == latestIndex)
        }
        return result
    }
}
