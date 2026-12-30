import Foundation
import XCTest
@testable import JingleCore

final class TimerLinkTests: XCTestCase {
    func testParsesMinutesAndLabel() {
        let url = URL(string: "jingle://timers?minutes=15&label=Tea")!
        XCTAssertEqual(TimerLink.parse(url), TimerLinkRequest(seconds: 15 * 60, label: "Tea"))
        XCTAssertTrue(AlarmLink.opensTimers(url))
    }

    func testHoursMinutesAndPathForm() {
        let url = URL(string: "jingle:///timer?hours=1&minutes=30")!
        XCTAssertEqual(TimerLink.parse(url), TimerLinkRequest(seconds: 90 * 60, label: nil))
    }

    func testBareTimersLinkDoesNotStartATimer() {
        XCTAssertNil(TimerLink.parse(URL(string: "jingle://timers")!))
        XCTAssertTrue(AlarmLink.opensTimers(URL(string: "jingle://timers")!))
    }

    func testRejectsShortLongAndOtherHosts() {
        XCTAssertNil(TimerLink.parse(URL(string: "jingle://timers?seconds=30")!))
        XCTAssertNil(TimerLink.parse(URL(string: "jingle://timers?hours=100")!))
        XCTAssertNil(TimerLink.parse(URL(string: "jingle://alarm?minutes=15")!))
        XCTAssertNil(TimerLink.parse(URL(string: "https://timers?minutes=15")!))
    }
}
