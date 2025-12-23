//
//  NiimbotPacket.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

import Foundation

public struct NiimbotPacket {
  let type: UInt8
  let data: Data
  let respOffset: UInt8
  
  var respCode: UInt8 {
    respOffset + type
  }

  public init(type: UInt8, data: Data, respOffset: UInt8 = 1) {
    self.type = type
    self.data = data
    self.respOffset = respOffset
  }
  
  public init(type: NiimbotRequestCode, data: Data, respOffset: UInt8 = 1) {
    self.init(type: type.rawValue, data: data, respOffset: respOffset)
  }

  public init?(fromBytes bytes: Data) {
    guard bytes.count >= 7 else { return nil }
    guard bytes.prefix(2) == Data([0x55, 0x55]) else { return nil }
    guard bytes.suffix(2) == Data([0xAA, 0xAA]) else { return nil }

    let type = bytes[2]
    let length = bytes[3]

    guard bytes.count == Int(length) + 7 else { return nil }

    let data = bytes.subdata(in: 4..<(4 + Int(length)))

    var checksum: UInt8 = type ^ length
    for byte in data {
      checksum ^= byte
    }

    guard checksum == bytes[bytes.count - 3] else { return nil }

    self.init(type: type, data: data)
  }

  public func toBytes() -> Data {
    var checksum: UInt8 = type ^ UInt8(data.count)
    for byte in data {
      checksum ^= byte
    }

    var result = Data([0x55, 0x55, type, UInt8(data.count)])
    result.append(data)
    result.append(contentsOf: [checksum, 0xAA, 0xAA])

    return result
  }
  
  /// Converts this packet's data bytes to an integer using big-endian byte ordering
  public func toInt() -> Int {
    self.data.withUnsafeBytes { bytes in
      bytes.bindMemory(to: UInt8.self).reversed().enumerated().reduce(0) { result, element in
        result + (Int(element.element) << (8 * element.offset))
      }
    }
  }
}

extension NiimbotPacket: CustomStringConvertible {
  public var description: String {
    let dataDescr = self.data.map { String(format: "0x%02X", $0) }.joined(separator: ", ")
    return "<NiimbotPacket type=\(type) data=\(dataDescr)>"
  }
}
