//@preconcurrency import CoreBluetooth
//import Foundation
//import os.log
//
///// Manages Bluetooth communication with NIIM printers.
//@MainActor
//public final class NiimBluetoothTransport: NSObject, ObservableObject {
//
//  // MARK: - Constants
//
//  /// NIIM printer Bluetooth service UUID (Serial Port Profile)
//  private static let serviceUUID = CBUUID(string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2")
//
//  /// Characteristic for writing data to printer
//  private static let writeCharacteristicUUID = CBUUID(
//    string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F")
//
//  /// Characteristic for reading data from printer
//  private static let notifyCharacteristicUUID = CBUUID(
//    string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F")
//
//  // Alternative UUIDs some printers use
//  private static let altServiceUUID = CBUUID(string: "49535343-FE7D-4AE5-8FA9-9FAFD205E455")
//  private static let altWriteCharacteristicUUID = CBUUID(
//    string: "49535343-8841-43F4-A8D4-ECBE34729BB3")
//  private static let altNotifyCharacteristicUUID = CBUUID(
//    string: "49535343-1E4D-4BD9-BA61-23C647249616")
//
//  // MARK: - Published Properties
//
//  @Published public private(set) var connectionState: NiimConnectionState = .disconnected
//  @Published public private(set) var discoveredPrinters: [NiimDiscoveredPrinter] = []
//
//  // MARK: - Private Properties
//
//  private var centralManager: CBCentralManager!
//  private var connectedPeripheral: CBPeripheral?
//  private var writeCharacteristic: CBCharacteristic?
//  private var notifyCharacteristic: CBCharacteristic?
//
//  private var pendingConnection: CheckedContinuation<Void, Error>?
//  private var pendingScan: CheckedContinuation<[NiimDiscoveredPrinter], Error>?
//  private var pendingWrite: CheckedContinuation<Void, Error>?
//
//  private var receivedData = Data()
//  private var dataHandler: ((Data) -> Void)?
//
//  private let logger = Logger(subsystem: "NiimPrint", category: "Bluetooth")
//
//  // MARK: - Initialization
//
//  public override init() {
//    super.init()
//    centralManager = CBCentralManager(delegate: nil, queue: nil)
//    centralManager.delegate = self
//  }
//
//  // MARK: - Public Methods
//
//  /// Scans for nearby NIIM printers.
//  /// - Parameter timeout: Scan duration in seconds
//  /// - Returns: Array of discovered printers
//  public func scan(timeout: TimeInterval = 5.0) async throws -> [NiimDiscoveredPrinter] {
//    if centralManager.state != .poweredOn {
//      // Wait for Bluetooth to be ready
//      try await waitForBluetoothReady()
//    }
//
//    discoveredPrinters.removeAll()
//
//    return try await withCheckedThrowingContinuation { continuation in
//      pendingScan = continuation
//
//      centralManager.scanForPeripherals(
//        withServices: nil,//[Self.serviceUUID, Self.altServiceUUID],
//        options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
//      )
//
//      // Stop scanning after timeout
//      Task {
//        try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
//        await MainActor.run {
//          self.centralManager.stopScan()
//          if let continuation = self.pendingScan {
//            self.pendingScan = nil
//            continuation.resume(returning: self.discoveredPrinters)
//          }
//        }
//      }
//    }
//  }
//
//  /// Connects to a discovered printer.
//  /// - Parameter printer: The printer to connect to
//  public func connect(to printer: NiimDiscoveredPrinter) async throws {
//    guard centralManager.state == .poweredOn else {
//      throw NiimPrinterError.bluetoothUnavailable
//    }
//
//    connectionState = .connecting
//
//    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
//      pendingConnection = continuation
//      centralManager.connect(printer.peripheral, options: nil)
//    }
//  }
//
//  /// Connects to a printer by its Bluetooth address/identifier.
//  /// - Parameter identifier: The UUID identifier of the peripheral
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
//    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
//      pendingConnection = continuation
//      centralManager.connect(peripheral, options: nil)
//    }
//  }
//
//  /// Disconnects from the currently connected printer.
//  public func disconnect() {
//    if let peripheral = connectedPeripheral {
//      centralManager.cancelPeripheralConnection(peripheral)
//    }
//    cleanup()
//  }
//
//  /// Sends data to the printer.
//  /// - Parameter data: The data to send
//  public func send(_ data: Data) async throws {
//    guard let peripheral = connectedPeripheral,
//      let characteristic = writeCharacteristic
//    else {
//      throw NiimPrinterError.notConnected
//    }
//
//    // Split into chunks if needed (BLE has MTU limits)
//    let mtu = peripheral.maximumWriteValueLength(for: .withResponse)
//    let chunkSize = min(mtu, 200)
//
//    var offset = 0
//    while offset < data.count {
//      let end = min(offset + chunkSize, data.count)
//      let chunk = data[offset..<end]
//
//      try await withCheckedThrowingContinuation {
//        (continuation: CheckedContinuation<Void, Error>) in
//        pendingWrite = continuation
//        peripheral.writeValue(Data(chunk), for: characteristic, type: .withResponse)
//      }
//
//      offset = end
//    }
//  }
//
//  /// Sends a packet to the printer.
//  /// - Parameter packet: The packet to send
////  public func send(packet: NiimPacket) async throws {
//    try await send(packet.toBytesWithLongLength())
//  }
//
//  /// Sets a handler for received data.
//  /// - Parameter handler: Closure called when data is received
//  public func setDataHandler(_ handler: @escaping (Data) -> Void) {
//    dataHandler = handler
//  }
//
//  // MARK: - Private Methods
//
//  private func waitForBluetoothReady() async throws {
//    for _ in 0..<50 {
//      if centralManager.state == .poweredOn {
//        return
//      }
//      if centralManager.state == .unsupported || centralManager.state == .unauthorized {
//        throw NiimPrinterError.bluetoothUnavailable
//      }
//      try await Task.sleep(nanoseconds: 100_000_000)  // 100ms
//    }
//    throw NiimPrinterError.bluetoothUnavailable
//  }
//

//}
//
//// MARK: - CBCentralManagerDelegate
//
//extension NiimBluetoothTransport: @MainActor CBCentralManagerDelegate {
//

//

//

//
//  public func centralManager(
//    _ central: CBCentralManager,
//    didFailToConnect peripheral: CBPeripheral,
//    error: Error?
//  ) {
////    Task { @MainActor in
//      logger.error("Failed to connect: \(error?.localizedDescription ?? "unknown error")")
//      cleanup()
//
//      if let continuation = pendingConnection {
//        pendingConnection = nil
//        continuation.resume(
//          throwing: NiimPrinterError.connectionFailed(
//            error?.localizedDescription ?? "Unknown error"))
//      }
////    }
//  }
//
//  public func centralManager(
//    _ central: CBCentralManager,
//    didDisconnectPeripheral peripheral: CBPeripheral,
//    error: Error?
//  ) {
////    Task { @MainActor in
//      logger.info("Disconnected from \(peripheral.name ?? "unknown")")
//      cleanup()
////    }
//  }
//}
//

//
//extension NiimBluetoothTransport: @MainActor CBPeripheralDelegate {
//

//

//
//  public func peripheral(
//    _ peripheral: CBPeripheral,
//    didWriteValueFor characteristic: CBCharacteristic,
//    error: Error?
//  ) {
////    Task { @MainActor in
//      if let error = error {
//        logger.error("Write failed: \(error.localizedDescription)")
//        if let continuation = pendingWrite {
//          pendingWrite = nil
//          continuation.resume(
//            throwing: NiimPrinterError.communicationError(error.localizedDescription))
//        }
//      } else {
//        if let continuation = pendingWrite {
//          pendingWrite = nil
//          continuation.resume()
//        }
//      }
////    }
//  }
//

//

//}
//

