import HaloFoundation

extension HaloErrorCopy {
    /// The device's check before App Lock opens Halo or is turned on or off (M20-15, D147). A dismissed prompt
    /// (`.cancelled`) isn't an error to show: callers don't ask for its sentence.
    static func appLock(_ error: HaloError) -> String {
        switch error {
        case .unsupported("NO_PASSCODE"):
            coreString("Set a passcode for this device in Settings first. App Lock uses it.")
        case .forbidden:
            coreString("Couldn't confirm it's you. Try again.")
        default:
            message(for: error)
        }
    }
}
