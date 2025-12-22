//
//  NiimbotBluetoothTransport.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

@preconcurrency import CoreBluetooth
import Foundation
import os

@MainActor @Observable
public final class NiimbotBluetoothTransport: NSObject {

  // MARK: - Constants

  /// NIIM printer Bluetooth service UUID (Serial Port Profile)
  private static let serviceUUID = CBUUID(string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2")

  /// Characteristic for writing data to printer
  private static let writeCharacteristicUUID = CBUUID(
    string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"
  )

  /// Characteristic for reading data from printer
  private static let notifyCharacteristicUUID = CBUUID(
    string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"
  )

  // Alternative UUIDs some printers use
  private static let altServiceUUID = CBUUID(string: "49535343-FE7D-4AE5-8FA9-9FAFD205E455")
  private static let altWriteCharacteristicUUID = CBUUID(
    string: "49535343-8841-43F4-A8D4-ECBE34729BB3"
  )
  private static let altNotifyCharacteristicUUID = CBUUID(
    string: "49535343-1E4D-4BD9-BA61-23C647249616"
  )

  // MARK: - Published Properties

  public private(set) var connectionState: NiimConnectionState = .disconnected
  public private(set) var discoveredPrinters: [NiimDiscoveredPrinter] = []
  public private(set) var messages: AsyncStream<Data>

  //  public let (messagesStream, messagesContinuation) = /*AsyncStream*/<Data>.makeStream()

  // MARK: - Private Properties

  private var centralManager: CBCentralManager!
  private var connectedPeripheral: CBPeripheral?
  private var writeCharacteristic: CBCharacteristic?
  private var notifyCharacteristic: CBCharacteristic?
  private let messagesContinuation: AsyncStream<Data>.Continuation

  private var scanStopTask: Task<(), Never>?

  //  private var receivedData = Data()

  private let logger = Logger(subsystem: "NiimPrint", category: "Bluetooth")

  // MARK: - Initialization

  public override init() {
    (messages, messagesContinuation) = AsyncStream<Data>.makeStream()
    super.init()
    centralManager = CBCentralManager(delegate: nil, queue: nil)
    centralManager.delegate = self
  }

  // MARK: - Public

  /// Starts scan for peripheral devices. Discovered supported printers are added to
  /// ``NiimbotBluetoothTransport/discoveredPrinters``.
  ///
  /// > Important:
  /// > The scan will be stopped automatically when a device is selected or after 30 seconds
  public func startScan() {
    centralManager.scanForPeripherals(
      withServices: nil,  // [Self.serviceUUID, Self.altServiceUUID],
      options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
    )

    scanStopTask = Task.detached(name: "stop-scan") { [weak self] in
      try? await Task.sleep(for: .seconds(30))
      guard !Task.isCancelled else { return }
      await MainActor.run { [weak self] in
        guard let self, self.centralManager.isScanning else { return }
        self.centralManager.stopScan()
      }
    }
  }

  public func connect(to printer: NiimDiscoveredPrinter) async throws {
    guard centralManager.state == .poweredOn else {
      throw NiimPrinterError.bluetoothUnavailable
    }

    connectionState = .connecting

    centralManager.connect(printer.peripheral)
  }

  public func disconnect() {
    if let peripheral = connectedPeripheral {
      centralManager.cancelPeripheralConnection(peripheral)
    }
    cleanup()
  }
  
  /// Sends data to the printer.
  /// - Parameter data: The data to send
  public func send(_ data: Data) async throws {
    guard let peripheral = connectedPeripheral,
      let characteristic = writeCharacteristic
    else {
      throw NiimPrinterError.notConnected
    }

    // Split into chunks if needed (BLE has MTU limits)
    let mtu = peripheral.maximumWriteValueLength(for: .withResponse)
    let chunkSize = min(mtu, 200)

    var offset = 0
    while offset < data.count {
      let end = min(offset + chunkSize, data.count)
      let chunk = data[offset..<end]

      peripheral.writeValue(Data(chunk), for: characteristic, type: .withResponse)
      offset = end
    }
  }

  /// Sends a packet to the printer.
  /// - Parameter packet: The packet to send
  public func send(packet: NiimbotPacket) async throws {
    try await send(packet.toBytes())
  }

  //  public func connect(identifier: UUID) async throws {
  //    guard centralManager.state == .poweredOn else {
  //      throw NiimPrinterError.bluetoothUnavailable
  //    }
  //
  //    let peripherals = centralManager.retrievePeripherals(withIdentifiers: [identifier])
  //    guard let peripheral = peripherals.first else {
  //      throw NiimPrinterError.deviceNotFound
  //    }
  //
  //    connectionState = .connecting
  //
  //    centralManager.connect(peripheral, options: nil)
  //  }

  private func cleanup() {
    connectedPeripheral = nil
    writeCharacteristic = nil
    notifyCharacteristic = nil
    scanStopTask?.cancel()
    //    receivedData.removeAll()
    messagesContinuation.finish()
    connectionState = .disconnected
  }
}

// MARK: - CBCentralManagerDelegate

extension NiimbotBluetoothTransport: @MainActor CBCentralManagerDelegate {
  public func centralManagerDidUpdateState(_ central: CBCentralManager) {
    logger.info("Bluetooth state: \(String(describing: central.state.rawValue))")
    if central.state != .poweredOn {
      cleanup()
    }
  }

  // MARK: Discovered Peripheral

  public func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
    logger.debug("Discovered something: \(name ?? "nil"), \(peripheral.identifier)")

    // Filter for NIIM printers (they typically have "NIIM" or model names in their name)
    let isNiimPrinter =
      name?.uppercased().contains("NIIM") == true || name?.uppercased().contains("D11") == true
      || name?.uppercased().contains("D110") == true || name?.uppercased().contains("B21") == true
      || name?.uppercased().contains("B18") == true || name?.uppercased().contains("B1") == true

    if isNiimPrinter {
      let printer = NiimDiscoveredPrinter(
        peripheral: peripheral,
        name: name ?? "Unknown NIIM Printer",
        rssi: RSSI.intValue
      )

      if !discoveredPrinters.contains(where: { $0.peripheral.identifier == peripheral.identifier }
      ) {
        discoveredPrinters.append(printer)
        logger.info("Discovered printer: \(printer.name)")
      }
    }
  }

  // MARK: Connected to Peripheral

  public func centralManager(
    _ central: CBCentralManager,
    didConnect peripheral: CBPeripheral
  ) {
    logger.info("Connected to \(peripheral.name ?? "unknown")")
    connectedPeripheral = peripheral
    peripheral.delegate = self
    peripheral.discoverServices([Self.serviceUUID, Self.altServiceUUID])
  }
}

// MARK: - CBPeripheralDelegate

extension NiimbotBluetoothTransport: @MainActor CBPeripheralDelegate {

  // MARK: Discovered Services

  public func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverServices error: Error?
  ) {
    if let error = error {
      logger.error("Service discovery failed: \(error.localizedDescription)")
      failConnection(with: error)
      return
    }

    guard let services = peripheral.services else { return }

    for service in services {
      logger.info("Discovered service: \(service.uuid)")
      peripheral.discoverCharacteristics(nil, for: service)
    }
  }

  // MARK: Discovered Characteristics

  public func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    if let error = error {
      logger.error("Characteristic discovery failed: \(error.localizedDescription)")
      failConnection(with: error)
      return
    }

    guard let characteristics = service.characteristics else { return }

    for characteristic in characteristics {
      logger.info("Discovered characteristic: \(characteristic.uuid)")

      // Check for write characteristic
      if characteristic.uuid == Self.writeCharacteristicUUID
        || characteristic.uuid == Self.altWriteCharacteristicUUID
        || characteristic.properties.contains(.write)
        || characteristic.properties.contains(.writeWithoutResponse)
      {
        writeCharacteristic = characteristic
        logger.info("Found write characteristic")
      }

      // Check for notify characteristic
      if characteristic.uuid == Self.notifyCharacteristicUUID
        || characteristic.uuid == Self.altNotifyCharacteristicUUID
        || characteristic.properties.contains(.notify)
      {
        notifyCharacteristic = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
        logger.info("Found notify characteristic")
      }
    }

    // Complete connection if we have what we need
    if writeCharacteristic != nil {
      logger.info("Connection completed")
      connectionState = .connected
      scanStopTask?.cancel()
      if centralManager.isScanning {
        centralManager.stopScan()
      }
    }
  }

  // MARK: - Characteristic Value Updated

  public func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    if let error = error {
      logger.error("Read failed: \(error.localizedDescription)")
      return
    } else {
      
    }

    if let data = characteristic.value {
      //      receivedData.append(data)
      logger.info("Got some data: \(data), \(NiimbotPacket(fromBytes: data)?.description ?? "nil")")
      messagesContinuation.yield(data)
    }
  }

  // MARK: Fail Connection

  private func failConnection(with error: Error) {
    cleanup()
    //    if let continuation = pendingConnection {
    //      pendingConnection = nil
    //      continuation.resume(throwing: NiimPrinterError.connectionFailed(error.localizedDescription))
    //    }
  }
}

// MARK: - NiimDiscoveredPrinter

/// Represents a discovered NIIM printer.
public struct NiimDiscoveredPrinter: Identifiable, Sendable, Equatable {
  public let id: UUID
  let peripheral: CBPeripheral
  public let name: String
  public let rssi: Int

  init(peripheral: CBPeripheral, name: String, rssi: Int) {
    self.id = peripheral.identifier
    self.peripheral = peripheral
    self.name = name
    self.rssi = rssi
  }
}
