//
//  NiimbotTests.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

import Testing

@testable import PrinterKit

@Suite("NiimbotTests", .tags(.niimbot))
struct NiimbotTests {

  static let packetInput: [(UInt8, [UInt8])] = [Int](0...10).map({ _ in
    (
      UInt8.random(in: UInt8.min..<UInt8.max),
      [Int](0...10).map({ _ in UInt8.random(in: UInt8.min..<UInt8.max) })
    )
  })
  @Test("NiimbotPacket validation", arguments: packetInput)
  func niimbotPacketValidation(type: UInt8, data: [UInt8]) {
    let checksum = data.reduce(into: type ^ UInt8(data.count), ^=)
    let expected: [UInt8] = [0x55, 0x55, type, UInt8(data.count)] + data + [checksum, 0xaa, 0xaa]
    #expect([UInt8](NiimbotPacket(type: type, data: .init(data)).toBytes()) == expected)
  }

  @Test("NiimbotPacket toBytes validation")
  func validateNiimbotPacketToBytes() {
    // Grabbed this value by running the python implementation with the values used to init actual
    let expected = 11_259_375
    let actual = NiimbotPacket(type: 0x69, data: .init([0xAB, 0xCD, 0xEF])).toInt()
    #expect(expected == actual)
  }
}

extension Tag {
  @Tag static var niimbot: Self
}
