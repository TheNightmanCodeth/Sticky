//import Foundation
//
//class NiimbotPacket {
//    let type: UInt8
//    let data: Data
//
//    init(type: UInt8, data: Data) {
//        self.type = type
//        self.data = data
//    }
//
//    convenience init?(fromBytes bytes: Data) {
//        guard bytes.count >= 7 else { return nil }
//        guard bytes.prefix(2) == Data([0x55, 0x55]) else { return nil }
//        guard bytes.suffix(2) == Data([0xAA, 0xAA]) else { return nil }
//
//        let type = bytes[2]
//        let length = bytes[3]
//
//        guard bytes.count == Int(length) + 7 else { return nil }
//
//        let data = bytes.subdata(in: 4..<(4 + Int(length)))
//
//        var checksum: UInt8 = type ^ length
//        for byte in data {
//            checksum ^= byte
//        }
//
//        guard checksum == bytes[bytes.count - 3] else { return nil }
//
//        self.init(type: type, data: data)
//    }
//
//    func toBytes() -> Data {
//        var checksum: UInt8 = type ^ UInt8(data.count)
//        for byte in data {
//            checksum ^= byte
//        }
//
//        var result = Data([0x55, 0x55, type, UInt8(data.count)])
//        result.append(data)
//        result.append(contentsOf: [checksum, 0xAA, 0xAA])
//
//        return result
//    }
//}
//
//extension NiimbotPacket: CustomStringConvertible {
//    var description: String {
//        return "<NiimbotPacket type=\(type) data=\(data)>"
//    }
//}
