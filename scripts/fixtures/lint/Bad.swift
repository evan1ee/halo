import os
import Combine

func bad(logger: Logger, id: String) {
    print("x")
    debugPrint("x")
    NSLog("x")
    logger.info("room \(id)")
    logger.info("ok \(id, privacy: .public) bad \(id)")
    Logger(subsystem: "s", category: "c").error("bad \(id)")
    os_log("bad \(id)")
    _ = DispatchSemaphore(value: 0)
}
