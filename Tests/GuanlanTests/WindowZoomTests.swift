import XCTest
import AppKit
@testable import Guanlan

@MainActor
final class WindowZoomTests: XCTestCase {
    func testZoomFrameCoversVisibleScreenArea() {
        let visible = NSRect(x: 0, y: 63, width: 1920, height: 987)
        let frame = WindowZoomController.zoomedFrame(for: visible)
        XCTAssertEqual(frame, visible)
        XCTAssertEqual(frame.width, 1920)
        XCTAssertEqual(frame.height, 987)
    }

    func testZoomFrameKeepsMenuBarAndDockExcluded() {
        let visible = NSRect(x: 100, y: 80, width: 1600, height: 900)
        let frame = WindowZoomController.zoomedFrame(for: visible)
        XCTAssertEqual(frame.origin, visible.origin)
        XCTAssertLessThan(frame.maxY, 1080, "不应覆盖菜单栏")
    }
}
