//
//  PrintClient.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/20/25.
//

import CoreGraphics
import Foundation

//import OSLog

@MainActor @Observable
public final class NiimPrintClient {
  public let transport: NiimbotBluetoothTransport = .init()
  public var currentPrinterInfo: NiimbotPrinterInfo = .init()
  private let logger = Logger.niim("Client")
  private var progress: Int = 0

  public init() {}

  private func setDensity(to density: NiimPrintDensity) async {
    do {
      let res = try await send(.setLabelDensity, [density.value], 16)
      if res.data.first != 1 {
        logger.error("Set density returned failure: \(res.description)")
      }
    } catch {
      logger.error("Failed to set density: \(error)")
    }
  }

  public func printImage(
    _ image: CGImage,
    labelDensity: NiimPrintDensity = .medium,
    labelType: NiimLabelType = .gapLabel
  ) async throws(NiimPrinterError) {
    // Set density
    let densityResponse = try await send(.setLabelDensity, [labelDensity.value], 16)
    if densityResponse.data.first != 1 { print("Failed set density") } else { print("Set density") }

    // Set type
    let typeResponse = try await send(.setLabelType, [.init(labelType.rawValue)], 16)
    if typeResponse.data.first != 1 { print("Failed to set type ig") } else { print("Set type") }

    // Start print
    let startPrintResponse = try await send(.startPrint, [1], 1)
    if startPrintResponse.data.first != 1 {
      print("Failed to start print")
    } else {
      print("Started print")
    }

    // Start page
    let startPagePrintResponse = try await send(.startPagePrint, [1], 1)
    if startPagePrintResponse.data.first != 1 {
      print("Failed to start page ig")
    } else {
      print("Started page")
    }

    // Set dimensions
    let bitmap = image.asBitmap()
    let (w, h) = (bitmap.width, bitmap.height)
    // The extra 1 in packBigEndianUInt16s call is for B1 only I believe
    let dimen = try await send(.setDimension, packBigEndianUInt16s(.init(w), .init(h), 1), 1)
    if dimen.data.first != 1 { print("Failed to set dimensions ig") } else { print("Set dimens") }

    // Send bitmap data packets
    for packet in ImageEncoder.encodeImageToPackets(image: bitmap) {
      try await transport.send(packet: packet)
    }

    // Send end page
    let endRes = try await send(.endPagePrint, [1], 1)
    if endRes.data.first != 1 { print("Failed to end page ig") } else { print("Ended page") }

    // This sleep might be okay as 0.5 only.
    try? await Task.sleep(for: .seconds(0.8))

    try await endPrint()
    print("Print complete?")
  }

  private func packBigEndianUInt16s(_ values: UInt16...) -> [UInt8] {
    var data = Data()
    for value in values {
      data.append(contentsOf: withUnsafeBytes(of: value.bigEndian) { Data($0) })
    }
    return .init(data)
  }

  private func endPrint() async throws(NiimPrinterError) {
    while try await send(.getPrintStatus, [1], 16).data[1] != 1 {
      try? await Task.sleep(for: .seconds(0.5))
    }
    while try await send(.endPrint, [1], 1).data.first != 1 {
      try? await Task.sleep(for: .seconds(0.1))
    }
  }

  private func send(_ type: NiimbotRequestCode, _ data: [UInt8], _ offset: UInt8)
    async throws(NiimPrinterError)
    -> NiimbotPacket
  {
    try await send(.init(type: type, data: .init(data), respOffset: offset))
  }

  private func send(_ packet: NiimbotPacket) async throws(NiimPrinterError) -> NiimbotPacket {
    do {
      try await transport.send(packet: packet)
      for await msg in transport.messages {
        if let response = NiimbotPacket(fromBytes: msg) {
          if response.type == packet.respCode || (packet.respCode == 49 && response.type == 51) {
            return response
          } else {
            logger.warning("Got \(response.type), expecting: \(packet.respCode)")
          }
        }
      }
    } catch {
      throw NiimPrinterError.communicationError(error.localizedDescription)
    }
    fatalError("This is unreachable")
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
