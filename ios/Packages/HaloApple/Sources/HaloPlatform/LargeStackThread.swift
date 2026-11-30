import Foundation

/// Runs work on a thread of its own with a stack large enough for deeply recursive system code (MetricKit's
/// `jsonRepresentation()`, D140). Dispatch queues' threads have small stacks (512 KB) that a deep call-stack tree overflows.
public enum LargeStackThread {
    /// 64 MB of address space (pages are used only as deep as the work goes). Measured on a Mac, serialising a call-stack
    /// tree takes about 2 KB a level: 512 KB overflowed at 250 levels, 16 MB at 5,000; 64 MB carries more than 10,000.
    public static let stackSize = 64 << 20

    /// Starts `work` on a new thread and returns at once; nothing waits for it.
    public static func run(name: String, _ work: @escaping @Sendable () -> Void) {
        let thread = Thread(block: work)
        thread.name = name
        thread.stackSize = stackSize
        thread.start()
    }
}
