import XCTest
@testable import NBrainMenaEInvoice

final class MenaEInvoiceTests: XCTestCase {
    func testZatcaArabicRoundTrip() throws {
        let inv = ZATCAInvoice(
            sellerName: "شركة إن برين للذكاء الاصطناعي",
            vatNumber: "310122393500003",
            timestamp: "2026-12-06T01:30:00Z",
            totalWithVAT: "1150.00",
            vatTotal: "150.00"
        )
        let qr = try MenaEInvoice.encodeZATCAQR(inv)
        let decoded = try MenaEInvoice.decodeZATCAQR(qr)
        XCTAssertEqual(decoded[1], inv.sellerName)
        XCTAssertEqual(decoded[2], inv.vatNumber)
        XCTAssertEqual(decoded[4], "1150.00")
    }

    func testBahrainAndUaeRates() {
        let calc = MenaEInvoice.calculateVATMinorUnits(netMinor: 100000, rateBps: MenaEInvoice.vatRatesBps["BH"]!)
        XCTAssertEqual(calc.vatMinor, 10000)
        XCTAssertEqual(calc.grossMinor, 110000)
        XCTAssertTrue(MenaEInvoice.isValidUAETRN("100123456789012"))
    }

    func testPureSwiftSHA256KnownVector() {
        XCTAssertEqual(
            MenaEInvoice.sha256Hex("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }
}
