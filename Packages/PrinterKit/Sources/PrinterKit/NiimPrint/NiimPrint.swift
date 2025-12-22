// NiimPrint - Swift library for NIIM label printers
// https://github.com/AndBondStyle/niimprint (Python reference)

/// NiimPrint is a Swift Package for connecting to and printing images
/// on NIIM (Niimbot) label printers via Bluetooth.
///
/// ## Overview
///
/// This library provides a simple API for:
/// - Scanning for nearby NIIM printers
/// - Connecting via Bluetooth
/// - Printing PNG images
///
/// ## Supported Printers
///
/// - NIIM D11
/// - NIIM D110
/// - NIIM B1
/// - NIIM B18
/// - NIIM B21
///
/// ## Quick Start
///
/// ```swift
/// import NiimPrint
///
/// // Create a client
/// let client = NiimPrinterClient(model: .b21)
///
/// // Scan for printers
/// let printers = try await client.scan()
///
/// // Connect to the first printer
/// if let printer = printers.first {
///     try await client.connect(to: printer)
///
///     // Print an image
///     try await client.print(image: myImage, density: .medium)
///
///     // Disconnect
///     client.disconnect()
/// }
/// ```
///
/// ## Requirements
///
/// - iOS 14.0+ / macOS 11.0+
/// - Bluetooth permission in Info.plist
///
/// Add to your Info.plist:
/// ```xml
/// <key>NSBluetoothAlwaysUsageDescription</key>
/// <string>Used to connect to NIIM label printers</string>
/// <key>NSBluetoothPeripheralUsageDescription</key>
/// <string>Used to connect to NIIM label printers</string>
/// ```

@_exported import Foundation

// Re-export all public types
//public typealias Printer = NiimPrinterClient
public typealias PrinterModel = NiimPrinterModel
public typealias PrintDensity = NiimPrintDensity
public typealias LabelType = NiimLabelType
//public typealias DiscoveredPrinter = NiimDiscoveredPrinter
public typealias ConnectionState = NiimConnectionState
public typealias PrinterError = NiimPrinterError
