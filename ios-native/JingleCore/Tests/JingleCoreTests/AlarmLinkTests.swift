import Foundation
import XCTest
@testable import JingleCore

final class AlarmLinkTests: XCTestCase {
    func testParsesHourMinuteAndLabel() {
        let url = URL(string: "jingle://alarm?hour=23&minute=11&label=Night")!
        XCTAssertEqual(AlarmLink.parse(url), AlarmLinkRequest(hour: 23, minute: 11, label: "Night"))
        XCTAssertTrue(AlarmLink.opensAlarms(url))
        XCTAssertFalse(AlarmLink.opensTimers(url))
    }

    func testPathFormAndDefaultLabel() {
        let url = URL(string: "jingle:///alarm?hour=7&minute=5")!
        XCTAssertEqual(AlarmLink.parse(url), AlarmLinkRequest(hour: 7, minute: 5, label: "Alarm"))
    }

    func testRejectsBadTimesAndOtherHosts() {
        XCTAssertNil(AlarmLink.parse(URL(string: "jingle://alarm?hour=24&minute=0")!))
        XCTAssertNil(AlarmLink.parse(URL(string: "jingle://alarm?hour=7&minute=60")!))
        XCTAssertNil(AlarmLink.parse(URL(string: "jingle://alarm?minute=11")!))
        XCTAssertNil(AlarmLink.parse(URL(string: "jingle://timers?hour=7&minute=0")!))
        XCTAssertNil(AlarmLink.parse(URL(string: "https://alarm?hour=7&minute=0")!))
        XCTAssertTrue(AlarmLink.opensTimers(URL(string: "jingle://timers")!))
    }

    func testArmOneShotReusesTheSameSlotAndStopsAtEight() {
        var library = AlarmLibrary(seeded: true, alarms: [])
        let first = library.armOneShot(hour: 23, minute: 11, label: "Night", id: "night-1")
        XCTAssertEqual(first?.id, "night-1")
        library.alarms[0].enabled = false
        let again = library.armOneShot(hour: 23, minute: 11, label: "  Night  ", id: "night-2")
        XCTAssertEqual(again?.id, "night-1")
        XCTAssertEqual(library.alarms.count, 1)
        XCTAssertTrue(library.alarms[0].enabled)

        for index in 0..<7 {
            XCTAssertNotNil(library.armOneShot(hour: index, minute: 0, label: "Slot \(index)", id: "slot-\(index)"))
        }
        XCTAssertEqual(library.alarms.count, 8)
        XCTAssertNil(library.armOneShot(hour: 9, minute: 9, label: "Overflow", id: "overflow"))
        XCTAssertEqual(library.alarms.count, 8)
    }
}
