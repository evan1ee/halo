#if canImport(UIKit)
import HaloDesignSystem
import Testing
import UIKit

@MainActor
struct BackMenuRemovalTests {
    @Test func backItemRefusesTheHistoryMenu() throws {
        BackMenuRemoval.install()
        BackMenuRemoval.install()  // a second call must not undo the first
        let item = UINavigationItem()
        let back = try #require(item.backBarButtonItem)
        back.menu = UIMenu(children: [UIAction(title: "Chats") { _ in }])
        #expect(back.menu == nil)
        #expect(item.backBarButtonItem === back)
    }

    @Test func aScreensOwnBackItemIsKept() {
        BackMenuRemoval.install()
        let item = UINavigationItem()
        let own = UIBarButtonItem(title: "Own", style: .plain, target: nil, action: nil)
        item.backBarButtonItem = own
        #expect(item.backBarButtonItem === own)
    }
}
#endif
