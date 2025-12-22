//
//  PrintClient.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/20/25.
//

import CoreGraphics
import Foundation

@MainActor @Observable
public final class NiimPrintClient {
  public let transport: NiimbotBluetoothTransport = .init()
  public var currentPrinterInfo: NiimbotPrinterInfo = .init()

  public init() {}

  public func printImage(
    _ image: CGImage,
    labelDensity: NiimPrintDensity = .medium,
    labelType: NiimLabelType = .gapLabel
//    dimensions: (w: UInt16, h: UInt16) = (240, 240)
  ) async throws {
    print("Printing...")
    // Set density to 3
    let densityResponse = try await send(.setLabelDensity, [labelDensity.value], 16)
    if densityResponse.data.first != 1 { print("Failed to set density ig") }
    else { print("Set density") }
    
    let typeResponse = try await send(.setLabelType, [0x01], 16)
    if typeResponse.data.first != 1 { print("Failed to set type ig") }
    else { print("Set type") }
    
    let startPrintResponse = try await send(.startPrint, [1], 1)
    if startPrintResponse.data.first != 1 { print("Failed to start print ig") }
    else { print("Started print") }
    
    let startPagePrintResponse = try await send(.startPagePrint, [1], 1)
    if startPagePrintResponse.data.first != 1 { print("Failed to start page ig") }
    else { print("Started page") }
    
    let dimen = try await send(.setDimension, packBigEndianUInt16s(.init(image.width), .init(image.height)), 1)
    if dimen.data.first != 1 { print("Failed to set dimensions ig") }
    else { print("Set dimens") }
    
    let packets = NiimbotImageEncoder.encodeImage(image)
    for imgPkt in packets.enumerated() {
      print("Sending packet \(imgPkt.offset)/\(packets.count)")
      try await transport.send(packet: imgPkt.element)
    }
    
    let endRes = try await send(.endPagePrint, [1], 1)
    if endRes.data.first != 1 { print("Failed to end page ig") }
    else { print("Ended page") }
    
    try? await Task.sleep(for: .seconds(0.3))
    
    while try await endPrint() == false {
      try? await Task.sleep(for: .seconds(0.1))
      print("Waiting for print to end...")
    }
    
    print("Print complete?")
  }

  private func packBigEndianUInt16s(_ values: UInt16...) -> [UInt8] {
    var data = Data()
    for value in values {
      let res = withUnsafeBytes(of: value.bigEndian) { $0 }
      data.append(contentsOf: withUnsafeBytes(of: value.bigEndian) { Data($0) })
    }
    return .init(data)
  }
  
  private func endPrint() async throws -> Bool {
    let pkt = try await send(.endPrint, [1], 1)
    return pkt.data.first == 1
  }

  private func send(_ type: NiimbotRequestCode, _ data: [UInt8], _ offset: UInt8) async throws
    -> NiimbotPacket
  {
    try await send(.init(type: type, data: .init(data), respOffset: offset))
  }

  private func send(_ packet: NiimbotPacket) async throws -> NiimbotPacket {
    try await transport.send(packet: packet)
    let start = Date()
    return try await withCheckedThrowingContinuation { continuation in
      Task {
        for await msg in transport.messages {
          guard Date().timeIntervalSince(start) < 2 else {
            print("Timed out sending \(packet.type) waiting for \(packet.respCode)")
            continuation.resume(throwing: NiimPrinterError.timeout)
            return
          }
          if let response = NiimbotPacket(fromBytes: msg) {
            print("Got \(response.type), expecting: \(packet.respCode)")
            if response.type == packet.respCode || (packet.respCode == 49 && response.type == 51) {
              continuation.resume(returning: response)
              return
            }
          }
        }
      }
    }
  }

  public func setLabelDensity(_ density: UInt8 = 3) async {
    let packet = NiimbotPacket(
      type: .setLabelDensity,
      data: .init([density]),
      respOffset: 16
    )

    do {
      try await transport.send(packet: packet)
      for await msg in transport.messages {
        if let response = NiimbotPacket(fromBytes: msg) {
          print("Got \(response.type), expecting: \(packet.respCode)")
          if response.type == packet.respCode {
            print("Info: setDensity \(response.toInt() == 0 ? "false" : "true")")
            break
          }
        }
      }
    } catch {

    }
  }

  public func getInfo() async {
    for key in [NiimbotInfo.battery, NiimbotInfo.battery] {
      let packet = NiimbotPacket(
        type: .getInfo,
        data: .init([key.rawValue]),
        respOffset: key.rawValue
      )

      do {
        try await transport.send(packet: packet)
        for await msg in transport.messages {
          if let response = NiimbotPacket(fromBytes: msg) {
            print("Got \(response.type), expecting: \(packet.respCode)")
            if response.type == packet.respCode {
              currentPrinterInfo.update(key, from: response)
              print("Info: batt \(currentPrinterInfo.battery ?? -1)")
              break
            }
          }
        }
      } catch { return }
    }

  }
}

@Observable
public class NiimbotPrinterInfo {
  public private(set) var serial: String?
  public private(set) var softwareVersion: Int?
  public private(set) var hardwareVersion: Int?
  public private(set) var battery: Int?

  func update(_ key: NiimbotInfo, from packet: NiimbotPacket) {
    print("updating \(key) from \(packet.type) | \(packet.data.description)")
    switch key {
    case .deviceSerial:
      // packet.data.hex() in python
      serial = String(data: packet.data, encoding: .utf8)
    case .softwareVersion:
      softwareVersion = packet.toInt() / 100
    case .hardwareVersion:
      hardwareVersion = packet.toInt() / 100
    case .battery:
      battery = packet.toInt() / 100
    default:
      return
    }
  }
}
