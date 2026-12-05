import Foundation

public enum MenaEInvoiceError: Error, Equatable {
    case emptySellerName
    case invalidSaudiVAT
    case invalidAmountFormat
    case tlvFieldTooLong(UInt8)
    case invalidBase64
    case truncatedTLV
}

public struct ZATCAInvoice: Equatable, Sendable {
    public let sellerName: String
    public let vatNumber: String
    public let timestamp: String
    public let totalWithVAT: String
    public let vatTotal: String

    public init(sellerName: String, vatNumber: String, timestamp: String, totalWithVAT: String, vatTotal: String) {
        self.sellerName = sellerName
        self.vatNumber = vatNumber
        self.timestamp = timestamp
        self.totalWithVAT = totalWithVAT
        self.vatTotal = vatTotal
    }
}

public struct MenaEInvoice {
    /// Verified 2026 standard VAT rates in basis points (1500 = 15.00%, 1000 = 10.00%, 500 = 5.00%).
    public static let vatRatesBps: [String: Int64] = [
        "SA": 1500,
        "EG": 1400,
        "AE": 500,
        "BH": 1000,
        "JO": 1600,
        "OM": 500
    ]

    public static func isValidSaudiVAT(_ vat: String) -> Bool {
        let trimmed = vat.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 15, trimmed.first == "3", trimmed.last == "3" else { return false }
        return trimmed.allSatisfy { $0.isASCII && $0.isNumber }
    }

    public static func isValidUAETRN(_ trn: String) -> Bool {
        let trimmed = trn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 15, trimmed.hasPrefix("100") else { return false }
        return trimmed.allSatisfy { $0.isASCII && $0.isNumber }
    }

    public static func calculateVATMinorUnits(netMinor: Int64, rateBps: Int64) -> (vatMinor: Int64, grossMinor: Int64) {
        let vat = (netMinor * rateBps + 5000) / 10000
        return (vat, netMinor + vat)
    }

    public static func encodeZATCAQR(_ invoice: ZATCAInvoice) throws -> String {
        let seller = invoice.sellerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !seller.isEmpty else { throw MenaEInvoiceError.emptySellerName }
        guard isValidSaudiVAT(invoice.vatNumber) else { throw MenaEInvoiceError.invalidSaudiVAT }

        let fields: [(UInt8, [UInt8])] = [
            (1, Array(seller.utf8)),
            (2, Array(invoice.vatNumber.utf8)),
            (3, Array(invoice.timestamp.utf8)),
            (4, Array(invoice.totalWithVAT.utf8)),
            (5, Array(invoice.vatTotal.utf8))
        ]
        var bytes: [UInt8] = []
        for (tag, val) in fields {
            guard val.count <= 255 else { throw MenaEInvoiceError.tlvFieldTooLong(tag) }
            bytes.append(tag)
            bytes.append(UInt8(val.count))
            bytes.append(contentsOf: val)
        }
        return Data(bytes).base64EncodedString()
    }

    public static func decodeZATCAQR(_ base64: String) throws -> [UInt8: String] {
        guard let data = Data(base64Encoded: base64.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw MenaEInvoiceError.invalidBase64
        }
        let raw = Array(data)
        var out: [UInt8: String] = [:]
        var idx = 0
        while idx < raw.count {
            guard idx + 2 <= raw.count else { throw MenaEInvoiceError.truncatedTLV }
            let tag = raw[idx]
            let len = Int(raw[idx + 1])
            idx += 2
            guard idx + len <= raw.count else { throw MenaEInvoiceError.truncatedTLV }
            let slice = Array(raw[idx..<(idx + len)])
            idx += len
            out[tag] = String(decoding: slice, as: UTF8.self)
        }
        return out
    }

    /// Pure-Swift FIPS 180-4 SHA-256 (cross-platform on iOS, macOS, and Linux without extra imports).
    public static func sha256Hex(_ text: String) -> String {
        let k: [UInt32] = [
            0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
            0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
            0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
            0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
            0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
            0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
            0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
            0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
        ]
        var msg = Array(text.utf8)
        let bitLen = UInt64(msg.count) * 8
        msg.append(0x80)
        while (msg.count % 64) != 56 { msg.append(0x00) }
        for shift in stride(from: 56, through: 0, by: -8) {
            msg.append(UInt8((bitLen >> shift) & 0xff))
        }
        var h: [UInt32] = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]
        @inline(__always) func rotr(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }
        for chunkStart in stride(from: 0, to: msg.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 64)
            for i in 0..<16 {
                let j = chunkStart + i * 4
                w[i] = (UInt32(msg[j]) << 24) | (UInt32(msg[j+1]) << 16) | (UInt32(msg[j+2]) << 8) | UInt32(msg[j+3])
            }
            for i in 16..<64 {
                let s0 = rotr(w[i-15], 7) ^ rotr(w[i-15], 18) ^ (w[i-15] >> 3)
                let s1 = rotr(w[i-2], 17) ^ rotr(w[i-2], 19) ^ (w[i-2] >> 10)
                w[i] = w[i-16] &+ s0 &+ w[i-7] &+ s1
            }
            var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7]
            for i in 0..<64 {
                let s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)
                let ch = (e & f) ^ ((~e) & g)
                let temp1 = hh &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ maj
                hh = g; g = f; f = e; e = d &+ temp1; d = c; c = b; b = a; a = temp1 &+ temp2
            }
            h[0] &+= a; h[1] &+= b; h[2] &+= c; h[3] &+= d
            h[4] &+= e; h[5] &+= f; h[6] &+= g; h[7] &+= hh
        }
        return h.map { String(format: "%08x", $0) }.joined()
    }
}
