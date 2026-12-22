import Extensions
import Foundation
import Testing

@Suite("Reading dates")
struct DateTests {
    private let christmas = Date(timeIntervalSince1970: 1_798_156_800)

    @Test("Reads the dates JavaScript sends, with milliseconds")
    func withMilliseconds() {
        #expect(Date(isoString: "2026-12-25T00:00:00.000Z") == christmas)
    }

    @Test("Reads dates without milliseconds")
    func withoutMilliseconds() {
        #expect(Date(isoString: "2026-12-25T00:00:00Z") == christmas)
    }

    @Test("Reads back the dates it writes")
    func roundTrip() {
        #expect(Date(isoString: christmas.isoString) == christmas)
    }

    @Test("Ignores anything that isn't a date", arguments: ["", "tomorrow", "2026-12-25"])
    func notADate(text: String) {
        #expect(Date(isoString: text) == nil)
    }
}
