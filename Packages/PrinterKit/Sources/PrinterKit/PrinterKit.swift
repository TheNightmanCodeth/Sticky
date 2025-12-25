@MainActor
public protocol PrinterTransport: Sendable {
  associatedtype DiscoveredPrinterType: DiscoveredPrinter
  associatedtype TransportError: Error
  associatedtype Packet: PrinterTransportPacket

  /// Stream of messages received from a connected printer
  var messages: AsyncStream<Data> { get }

  /// Stream of discovered ``DiscoveredPrinterType``s
  var discoveredPrinters: AsyncStream<DiscoveredPrinterType> { get }

  /// State of the printer connection
  var connectionState: ConnectionState { get }

  /// Start scanning for printers. Discovered printers will be pushed to the ``discoveredPrinters``
  /// stream for consumption until ``stopScanning()`` is called.
  func startScanning()

  /// Stop scanning for printers. Discovered printers will stop being pushed to the ``discoveredPrinters``
  /// stream until ``startScanning()`` is called again.
  func stopScanning()

  /// Connect to a printer
  /// - Parameter printer: The printer to connect to
  /// - Throws: ``TransportError`` when connection fails
  func connect(to printer: DiscoveredPrinterType) async throws(TransportError)

  /// Disconnects from the connected printer
  func disconnect()

  /// Sends data to the connected printer
  /// - Parameter data: The data to send to the printer
  /// - Throws: ``TransportError`` when sending the data fails
  func send(data: Data) async throws(TransportError)

  /// Sends a single packet to the connected printer
  /// - Parameter packet: The packet to send to the printer
  /// - Throws: ``TransportError`` when sending the data fails
  func send(_ packet: Packet) async throws(TransportError)
}

//extension PrinterTransport {
//  func send(_ packet: Packet) async throws(TransportError) {
//    try await send(data: packet.toBytes())
//  }
//}

public protocol PrinterTransportPacket {
  func toBytes() -> Data
  init?(fromBytes bytes: Data)
}

@globalActor
public actor PrinterTransportActor {
  public static let shared = PrinterTransportActor()
}
