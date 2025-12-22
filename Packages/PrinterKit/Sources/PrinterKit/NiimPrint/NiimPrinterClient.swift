//import Foundation
//import os.log
//
//#if canImport(UIKit)
//  import UIKit
//#elseif canImport(AppKit)
//  import AppKit
//#endif
//
///// Main client for interacting with NIIM printers.
//@MainActor
//public final class NiimPrinterClient: ObservableObject {
//
//  // MARK: - Published Properties
//
//  @Published public private(set) var connectionState: NiimConnectionState = .disconnected
//  @Published public private(set) var printerInfo: NiimPrinterInfo?
//
//  // MARK: - Properties
//
//  /// The printer model being used.
//  public let model: NiimPrinterModel
//
//  /// The Bluetooth transport layer.
//  public let transport: NiimBluetoothTransport
//
//  /// The image encoder.
//  private let encoder: NiimImageEncoder
//
//  /// Response timeout in seconds.
//  public var responseTimeout: TimeInterval = 5.0
//
//  /// Delay between print lines in milliseconds.
//  public var printLineDelay: UInt64 = 10
//
//  private let logger = Logger(subsystem: "NiimPrint", category: "Client")
//
//  private var responseBuffer = Data()
//  private var pendingResponse: CheckedContinuation<NiimPacket?, Error>?
//  private var expectedResponseCommand: UInt8?
//
//  // MARK: - Initialization
//
//  /// Creates a new printer client.
//  /// - Parameter model: The printer model (defaults to B21)
//  public init(model: NiimPrinterModel = .b21) {
//    self.model = model
//    self.transport = NiimBluetoothTransport()
//    self.encoder = NiimImageEncoder(model: model)
//
//    setupDataHandler()
//  }
//
//  // MARK: - Connection
//
//  /// Scans for nearby NIIM printers.
//  /// - Parameter timeout: Scan duration in seconds
//  /// - Returns: Array of discovered printers
//  public func scan(timeout: TimeInterval = 5.0) async throws -> [NiimDiscoveredPrinter] {
//    try await transport.scan(timeout: timeout)
//  }
//
//  /// Connects to a discovered printer.
//  /// - Parameter printer: The printer to connect to
//  public func connect(to printer: NiimDiscoveredPrinter) async throws {
//    try await transport.connect(to: printer)
//    connectionState = .connected
//
//    // Get printer info
//    try await refreshPrinterInfo()
//  }
//
//  /// Connects to a printer by its identifier.
//  /// - Parameter identifier: The UUID identifier of the peripheral
//  public func connect(identifier: UUID) async throws {
//    try await transport.connect(identifier: identifier)
//    connectionState = .connected
//
//    try await refreshPrinterInfo()
//  }
//
//  /// Disconnects from the printer.
//  public func disconnect() {
//    transport.disconnect()
//    connectionState = .disconnected
//    printerInfo = nil
//  }
//
//  // MARK: - Printing
//
//  /// Prints an image.
//  /// - Parameters:
//  ///   - image: The image to print
//  ///   - density: Print density (1-5)
//  ///   - quantity: Number of copies
//  ///   - labelType: Label type
//  ///   - rotate: Rotation angle (0, 90, 180, 270)
//  public func print(
//    image: NiimImage,
//    density: NiimPrintDensity = .medium,
//    quantity: Int = 1,
//    labelType: NiimLabelType = .gapLabel,
//    rotate: Int = 0
//  ) async throws {
//    guard connectionState == .connected else {
//      throw NiimPrinterError.notConnected
//    }
//
//    connectionState = .printing
//
//    do {
//      // Encode image
//      let (packets, width, height) = try encoder.encode(image: image, rotate: rotate)
//
//      logger.info("Printing image: \(width)x\(height), \(packets.count) lines")
//      
//      try await printClear()
//
//      // Configure printer
//      try await setLabelDensity(density.value)
//      try await setLabelType(labelType.value)
//
//      // Start print job
//      try await startPrint(totalPages: UInt16(quantity))
//      try await startPagePrint()
//      try await setPageSize(width: UInt16(width), height: UInt16(height))
//      try await setQuantity(UInt16(quantity))
//
//      // Send image data
//      for (index, packet) in packets.enumerated() {
//          try await sendPrintLineAndWait(packet: packet)
//          
//          // Progress logging
//          if index % 10 == 0 || index == packets.count - 1 {
//              logger.debug("Sent line \(index + 1)/\(packets.count)")
//          }
//      }
//      
//      // Send image data
//      for (index, packet) in packets.enumerated() {
//          try await sendPrintLineAndWait(packet: packet)
//          
//          // Progress logging
//          if index % 10 == 0 || index == packets.count - 1 {
//              logger.debug("Sent line \(index + 1)/\(packets.count)")
//          }
//      }
//
//      // Wait for printer to process all lines
//      try await Task.sleep(nanoseconds: 500_000_000) // 500ms
//
//      // End print job
//      try await endPagePrint()
//      try await endPrint()
//
//      // Wait for print to complete
//      try await waitForPrintComplete()
//
//      logger.info("Print completed successfully")
//      connectionState = .connected
//
//    } catch {
//      connectionState = .connected
//      throw error
//    }
//  }
//  
//  private func printClear() async throws {
//      let packet = NiimPacket(command: NiimRequestCode.printClear.rawValue, bytes: [0x01])
//      try await transport.send(packet: packet)
//      try await Task.sleep(nanoseconds: 100_000_000) // 100ms
//      responseBuffer.removeAll()
//  }
//  
//  private func sendPrintLineAndWait(packet: NiimPacket) async throws {
//      let expectedResponse: UInt8 = model.usesLegacyPrintLine ?
//          NiimResponseCode.printBitmapLegacy.rawValue :
//          NiimResponseCode.printBitmap.rawValue
//      
//      // Use standard packet format, not long length
//      try await transport.send(packet.toBytesWithLongLength())
//      
//      // Wait for acknowledgment with short timeout
//      let deadline = Date().addingTimeInterval(0.5)
//      while Date() < deadline {
//          let packets = NiimPacket.parse(from: responseBuffer)
//          for received in packets {
//              if received.command == expectedResponse {
//                  responseBuffer.removeAll()
//                  return
//              }
//          }
//          try await Task.sleep(nanoseconds: 10_000_000) // 10ms
//      }
//      
//      // If no ACK received, continue anyway but with delay
//      responseBuffer.removeAll()
//      try await Task.sleep(nanoseconds: 30_000_000) // 30ms fallback delay
//  }
//
//  /// Prints a PNG image from data.
//  /// - Parameters:
//  ///   - pngData: PNG image data
//  ///   - density: Print density
//  ///   - quantity: Number of copies
//  ///   - labelType: Label type
//  ///   - rotate: Rotation angle
//  public func print(
//    pngData: Data,
//    density: NiimPrintDensity = .medium,
//    quantity: Int = 1,
//    labelType: NiimLabelType = .gapLabel,
//    rotate: Int = 0
//  ) async throws {
//    #if canImport(UIKit)
//    guard let image = UIImage(data: pngData).cgImage else {
//        throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
//      }
//    #elseif canImport(AppKit)
//    guard let image = NSImage(data: pngData)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
//        throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
//      }
//    #endif
//
//    try await print(
//      image: image,
//      density: density,
//      quantity: quantity,
//      labelType: labelType,
//      rotate: rotate
//    )
//  }
//
//  /// Prints an image from a file URL.
//  /// - Parameters:
//  ///   - url: URL to the image file
//  ///   - density: Print density
//  ///   - quantity: Number of copies
//  ///   - labelType: Label type
//  ///   - rotate: Rotation angle
//  public func print(
//    url: URL,
//    density: NiimPrintDensity = .medium,
//    quantity: Int = 1,
//    labelType: NiimLabelType = .gapLabel,
//    rotate: Int = 0
//  ) async throws {
//    let data = try Data(contentsOf: url)
//    try await print(
//      pngData: data,
//      density: density,
//      quantity: quantity,
//      labelType: labelType,
//      rotate: rotate
//    )
//  }
//
//  // MARK: - Printer Commands
//
//  /// Refreshes printer information.
//  public func refreshPrinterInfo() async throws {
//    let batteryLevel = try await getInfo(.batteryLevel, expectedResponse: 0x4A)
//    let softwareVersion = try await getInfo(.softwareVersion, expectedResponse: 0x49)
//
//    printerInfo = NiimPrinterInfo(
//      model: model,
//      batteryLevel: batteryLevel,
//      softwareVersion: softwareVersion
//    )
//  }
//
//  /// Gets printer info for a specific key.
//  /// - Parameter key: The info key
//  /// - Returns: Info value as integer
//  public func getInfo(_ key: NiimInfoKey, expectedResponse: UInt8? = nil) async throws -> Int {
//    let packet = NiimPacket(command: NiimRequestCode.getInfo.rawValue, bytes: [key.rawValue])
//
//    if let response = try await sendAndReceive(
//      packet: packet, expectedResponse: expectedResponse ?? NiimResponseCode.getInfo.rawValue)
//    {
//      if let result = response.data.last {
//        return Int(result)
//      }
////      if response.data.count >= 2 {
////        return Int(response.data[1])
////      } else if let num = response.data.first, response.data.count == 1 {
////        return Int(response.data[0])
////      }
//    }
//
//    return 0
//  }
//
//  /// Sends heartbeat to keep connection alive.
//  public func heartbeat() async throws {
//    let packet = NiimPacket(command: NiimRequestCode.heartbeat.rawValue, bytes: [0x01])
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.heartbeat.rawValue)
//  }
//
//  // MARK: - Private Print Commands
//
//  private func setLabelDensity(_ density: UInt8) async throws {
//    let packet = NiimPacket(command: NiimRequestCode.setLabelDensity.rawValue, bytes: [density])
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.setLabelDensity.rawValue)
//  }
//
//  private func setLabelType(_ type: UInt8) async throws {
//    let packet = NiimPacket(command: NiimRequestCode.setLabelType.rawValue, bytes: [type])
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.setLabelType.rawValue)
//  }
//
//  private func startPrint(totalPages: UInt16) async throws {
//    var data = Data()
//    data.append(UInt8((totalPages >> 8) & 0xFF))
//    data.append(UInt8(totalPages & 0xFF))
//
//    let packet = NiimPacket(command: NiimRequestCode.printStart.rawValue, data: data)
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.printStart.rawValue)
//  }
//
//  private func endPrint() async throws {
//    let packet = NiimPacket(command: NiimRequestCode.printEnd.rawValue, bytes: [0x01])
//    try await transport.send(packet: packet)
//    // Don't wait for response
//    try await Task.sleep(nanoseconds: 100_000_000) // 100ms delay instead
//  }
//
//  private func startPagePrint() async throws {
//    let packet = NiimPacket(command: NiimRequestCode.pageStart.rawValue)
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.pageStart.rawValue)
//  }
//
//  private func endPagePrint() async throws {
//    let packet = NiimPacket(command: NiimRequestCode.pageEnd.rawValue)
//    try await transport.send(packet: packet)
//    // Don't wait for response - some printers don't send one
//    try await Task.sleep(nanoseconds: 100_000_000) // 100ms delay instead
//  }
//
//  private func setPageSize(width: UInt16, height: UInt16) async throws {
//    var data = Data()
//    data.append(UInt8((height >> 8) & 0xFF))
//    data.append(UInt8(height & 0xFF))
//    data.append(UInt8((width >> 8) & 0xFF))
//    data.append(UInt8(width & 0xFF))
//
//    let packet = NiimPacket(command: NiimRequestCode.setPageSize.rawValue, data: data)
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.setPageSize.rawValue)
//  }
//
//  private func setQuantity(_ quantity: UInt16) async throws {
//    var data = Data()
//    data.append(UInt8((quantity >> 8) & 0xFF))
//    data.append(UInt8(quantity & 0xFF))
//
//    let packet = NiimPacket(command: NiimRequestCode.setQuantity.rawValue, data: data)
//    _ = try await sendAndReceive(
//      packet: packet, expectedResponse: NiimResponseCode.setQuantity.rawValue)
//  }
//  
//  private func waitForPrintComplete() async throws {
//    // Simple approach: wait a fixed time based on image size
//    // More complex status polling often fails due to timing issues
//    try await Task.sleep(nanoseconds: 500_000_000) // 500ms base delay
//    
//    // Optionally try to check status, but don't fail if it times out
//    for _ in 0..<5 {
//      let packet = NiimPacket(command: NiimRequestCode.getPrintStatus.rawValue, bytes: [0x01])
//      try await transport.send(packet: packet)
//      try await Task.sleep(nanoseconds: 200_000_000) // 200ms
//      
//      // Check buffer for any status response
//      let packets = NiimPacket.parse(from: responseBuffer)
//      for received in packets {
//        if received.command == NiimResponseCode.getPrintStatus.rawValue {
//          if received.data.count >= 4 {
//            let progress1 = received.data[2]
//            let progress2 = received.data[3]
//            if progress1 >= 100 && progress2 >= 100 {
//              responseBuffer.removeAll()
//              return
//            }
//          }
//        }
//      }
//      responseBuffer.removeAll()
//    }
//    
//    // If we get here, just assume it worked after the delays
//    logger.info("Print status polling inconclusive, assuming complete")
//  }
//
//  // MARK: - Communication
//
//  private func setupDataHandler() {
//    transport.setDataHandler { [weak self] data in
////      Task { @MainActor [weak self] in
//        self?.handleReceivedData(data)
////      }
//    }
//  }
//
//  private func handleReceivedData(_ data: Data) {
//    responseBuffer.append(data)
//
//    // Try to parse packets
//    let packets = NiimPacket.parse(from: responseBuffer)
//
//    for packet in packets {
//      logger.debug("Received: \(packet)")
//
//      if let expected = expectedResponseCommand, packet.command == expected {
//        expectedResponseCommand = nil
//
//        if let continuation = pendingResponse {
//          pendingResponse = nil
//          continuation.resume(returning: packet)
//        }
//      }
//    }
//
//    // Clear buffer after parsing
////    if !packets.isEmpty {
////      responseBuffer.removeAll()
////    }
//  }
//
//  private func sendAndReceive(packet: NiimPacket, expectedResponse: UInt8) async throws
//    -> NiimPacket?
//  {
//    responseBuffer.removeAll()
//    try await transport.send(packet: packet)
//    
//    let deadline = Date().addingTimeInterval(responseTimeout)
//    
//    while Date() < deadline {
//      let packets = NiimPacket.parse(from: responseBuffer)
//      for received in packets {
//        logger.debug("Received: \(received)")
//        if received.command == expectedResponse {
//          responseBuffer.removeAll()
//          return received
//        }
//      }
//      try await Task.sleep(nanoseconds: 50_000_000) // 50ms
//    }
//    
//    logger.warning("Timeout waiting for response 0x\(String(format: "%02X", expectedResponse))")
//    responseBuffer.removeAll()
//    return nil
//  }
//}
//
//// MARK: - Printer Info
//
///// Information about the connected printer.
//public struct NiimPrinterInfo: Sendable {
//  public let model: NiimPrinterModel
//  public let batteryLevel: Int
//  public let softwareVersion: Int
//
//  public var batteryPercentage: Int {
//    return min(100, max(0, batteryLevel))
//  }
//}
