import Foundation
import Testing
import HaloPlatform

@Suite("LargeStackThread (D140)")
struct LargeStackThreadTests {
    /// A JSON tree as deep as a long hang's call-stack tree (`subFrames` inside `subFrames`).
    private static func callStackTree(depth: Int) -> [String: Any] {
        var frame: [String: Any] = ["binaryName": "Halo", "sampleCount": 1]
        for level in 0..<depth { frame = ["address": level, "binaryName": "Halo", "subFrames": [frame]] }
        return ["callStacks": [["callStackRootFrames": [frame]]]]
    }

    @Test("Work runs on a thread with a 64 MB stack, deep enough to serialise a call-stack tree of 4,000 frames (512 KB overflows at 250)")
    func deepSerialisation() async {
        // Built, serialised and freed on that thread: freeing a tree this deep recurses too.
        let (stack, bytes) = await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            LargeStackThread.run(name: "test.large-stack") {
                let count = autoreleasepool {
                    let tree = Self.callStackTree(depth: 4_000)
                    return (try? JSONSerialization.data(withJSONObject: tree, options: [.sortedKeys]))?.count ?? 0
                }
                continuation.resume(returning: (Thread.current.stackSize, count))
            }
        }
        #expect(stack >= LargeStackThread.stackSize)
        #expect(bytes > 4_000 * 20)
    }
}
