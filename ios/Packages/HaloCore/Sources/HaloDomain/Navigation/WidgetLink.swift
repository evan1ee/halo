import Foundation

/// Links the widgets open Halo with. The scheme isn't registered with the system: a widget reaches its own app anyway, and a
/// website or another app can't use them.
public enum WidgetLink {
    public static let today = URL(string: "one.mbm.halo:today")
}
