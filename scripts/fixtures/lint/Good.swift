import os
import Combine  // combine-bridge: bridging Apple API in fixture

func good(logger: Logger, id: String) {
    logger.info("constant")
    logger.info("room \(id, privacy: .private)")
    logger.info("a \(id, privacy: .public) b \(id, privacy: .private(mask: .hash))")
    logger.debug("\(id, privacy: .public) code=\(id, privacy: .public)")
    Logger(subsystem: "s", category: "c").error("ok \(id, privacy: .public)")
    let message = "plain \(id)"
    _ = message
}
