//
//  NiimbotBluetoothTransport.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

@preconcurrency import CoreBluetooth
import Foundation

@MainActor
public final class BluetoothPrinterTransport: NSObject, PrinterTransport {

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

  public private(set) var connectionState: ConnectionState = .disconnected
  public private(set) var discoveredPrinters: AsyncStream<BluetoothDiscoveredPrinter>
  public private(set) var messages: AsyncStream<Data>

  //  public let (messagesStream, messagesContinuation) = /*AsyncStream*/<Data>.makeStream()

  // MARK: - Private Properties

  private var centralManager: CBCentralManager!
  private var connectedPeripheral: CBPeripheral?
  private var writeCharacteristic: CBCharacteristic?
  private var notifyCharacteristic: CBCharacteristic?
  private let messagesContinuation: AsyncStream<Data>.Continuation
  private let discoveredPrintersContinuation: AsyncStream<BluetoothDiscoveredPrinter>.Continuation

  private let logger = Logger.niim("Bluetooth")

  // MARK: - Initialization

  public override init() {
    (messages, messagesContinuation) = AsyncStream<Data>.makeStream()
    (discoveredPrinters, discoveredPrintersContinuation) = AsyncStream<BluetoothDiscoveredPrinter>
      .makeStream()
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
  public func startScanning() {
    centralManager.scanForPeripherals(
      withServices: nil,  // [Self.serviceUUID, Self.altServiceUUID],
      options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
    )
  }

  public func stopScanning() {
    centralManager.stopScan()
  }

  public func connect(to printer: BluetoothDiscoveredPrinter) async throws(NiimPrinterError) {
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
  public func send(data: Data) async throws(NiimPrinterError) {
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
  public func send(_ packet: NiimbotPacket) async throws(NiimPrinterError) {
    try await send(data: packet.toBytes())
  }

  private func cleanup() {
    connectedPeripheral = nil
    writeCharacteristic = nil
    notifyCharacteristic = nil
    messagesContinuation.finish()
    connectionState = .disconnected
  }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothPrinterTransport: @MainActor CBCentralManagerDelegate {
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

    if let name, isNiimPrinter(name) {
      logger.info("Discovered printer: \(name)")
      let printer = BluetoothDiscoveredPrinter(
        peripheral: peripheral,
        name: name,
        rssi: RSSI.intValue
      )
      discoveredPrintersContinuation.yield(printer)
    }
  }

  private func isNiimPrinter(_ name: String) -> Bool {
    let keywords = ["NIIM", "D11", "D110", "B21", "B18", "B1"]
    return keywords.contains(where: { name.contains($0) })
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

extension BluetoothPrinterTransport: @MainActor CBPeripheralDelegate {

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
      if isWriteCharacteristic(characteristic) {
        writeCharacteristic = characteristic
        logger.info("Found write characteristic")
      }

      // Check for notify characteristic
      if isNotifyCharacteristic(characteristic) {
        notifyCharacteristic = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
        logger.info("Found notify characteristic")
      }
    }

    // Complete connection if we have what we need
    if writeCharacteristic != nil {
      logger.info("Connection completed")
      connectionState = .connected
      if centralManager.isScanning {
        centralManager.stopScan()
      }
    }
  }

  private func isWriteCharacteristic(_ characteristic: CBCharacteristic) -> Bool {
    characteristic.uuid == Self.writeCharacteristicUUID
      || characteristic.uuid == Self.altWriteCharacteristicUUID
      || characteristic.properties.contains(.write)
      || characteristic.properties.contains(.writeWithoutResponse)
  }

  private func isNotifyCharacteristic(_ characteristic: CBCharacteristic) -> Bool {
    characteristic.uuid == Self.notifyCharacteristicUUID
      || characteristic.uuid == Self.altNotifyCharacteristicUUID
      || characteristic.properties.contains(.notify)
  }

  // MARK: - Characteristic Value Updated

  public func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    if let error {
      logger.error("Read failed: \(error.localizedDescription)")
      return
    }

    if let data = characteristic.value {
      logger.info("Got some data: \(data), \(NiimbotPacket(fromBytes: data)?.description ?? "nil")")
      messagesContinuation.yield(data)
    }
  }

  // MARK: Fail Connection

  private func failConnection(with error: Error) {
    cleanup()
  }
}

// MARK: - NiimDiscoveredPrinter

public protocol DiscoveredPrinter: Identifiable, Sendable, Equatable {
  var name: String { get }
}

/// Represents a discovered NIIM printer.
public struct BluetoothDiscoveredPrinter: DiscoveredPrinter {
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
