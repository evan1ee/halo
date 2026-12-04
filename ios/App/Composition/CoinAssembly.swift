import Foundation
import HaloApplication
import HaloDomain
import HaloMatrixAdapter

/// Halo Coin's composition (docs/coin/CLIENT.md §1): one adapter object reads ledgers, sends, and names this session's device.
extension AppRoot {
    static func coin(_ transport: MatrixCoinTransport) -> MessageSearchEngine.Coin {
        MessageSearchEngine.Coin(source: transport, transport: transport, identity: { await transport.identity() },
                                  isMember: { await transport.isJoinedMember($0, in: $1) })
    }
}
