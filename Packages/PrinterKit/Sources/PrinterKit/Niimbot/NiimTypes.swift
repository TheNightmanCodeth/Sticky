import Foundation

/// Request command codes for NIIM printer protocol.
///
/// Based on protocol documentation from:
/// - https://printers.niim.blue/interfacing/proto/
/// - https://github.com/AndBondStyle/niimprint
/// - https://github.com/MultiMote/niimbluelib
public enum NiimRequestCode: UInt8, Sendable {
  // Print Job Control
  case printStart = 0x01  // Start print job
  case printEnd = 0xF3  // End print job
  case pageStart = 0x03  // Start page
  case pageEnd = 0xE3  // End page

  // Configuration
  case setLabelType = 0x23  // Set label type (gap/black mark/continuous)
  case setLabelDensity = 0x21  // Set print density (1-5)
  case setPageSize = 0x13  // Set page dimensions (width/height)
  case setQuantity = 0x15  // Set number of copies

  // Information
  case getInfo = 0x40  // Get printer info
  case getRfid = 0x1A  // Get RFID/label info
  case heartbeat = 0xDC  // Keep-alive heartbeat
  case getPrintStatus = 0xB3  // Get print progress status

  // Image Data
  case printBitmap = 0x85  // Print bitmap row (standard)
  case printBitmapLegacy = 0x83  // Print bitmap row (D11 legacy)
  case printEmptyRow = 0x84  // Print empty/white row

  // Misc
  case calibrate = 0xE4  // Calibrate label sensor
  case printClear = 0x20  // Clear print buffer
}

/// Response command codes from NIIM printer.
/// Response codes are typically request code + 0x01 (or similar offset).
public enum NiimResponseCode: UInt8, Sendable {
    case printStart = 0x02
    case printEnd = 0xF4
    case pageStart = 0x04
    case pageEnd = 0xE4           // Keep this - we'll make it optional
    
    case setLabelType = 0x33
    case setLabelDensity = 0x31
    case setPageSize = 0x14
    case setQuantity = 0x16
    
    case getInfo = 0x41
    case getRfid = 0x1B
    case heartbeat = 0xDD
    case getPrintStatus = 0xB3
    
    case printBitmap = 0x86
    case printBitmapLegacy = 0x84
    case printClear = 0x30
    
    case pageEndAlt = 0xDB        // Some printers use this
    case genericAck = 0x00        // Generic acknowledgment
}

/// Info keys for getInfo command.
public enum NiimInfoKey: UInt8, Sendable {
  case density = 0x01
  case printSpeed = 0x02
  case labelType = 0x03
  case languageType = 0x06
  case autoShutdownTime = 0x07
  case deviceType = 0x08
  case softwareVersion = 0x09
  case batteryLevel = 0x0A
  case deviceSerial = 0x0B
  case hardwareVersion = 0x0C
}

/// Supported NIIM printer models.
public enum NiimPrinterModel: String, Sendable, CaseIterable {
  case d11
  case d110
  case b1
  case b18
  case b21

  /// Maximum print width in pixels for this model.
  public var maxWidth: Int {
    switch self {
    case .d11, .d110:
      return 96
    case .b1, .b18, .b21:
      return 384
    }
  }

  /// Printer resolution in pixels per mm.
  public var pixelsPerMm: Double {
    return 8.0  // ~203 DPI
  }

  /// Whether this model uses legacy print line command.
  public var usesLegacyPrintLine: Bool {
    switch self {
    case .d11:
      return true
    case .d110, .b1, .b18, .b21:
      return false
    }
  }
}

/// Print density levels.
public enum NiimPrintDensity: Int, Sendable, CaseIterable {
  case lightest = 1
  case light = 2
  case medium = 3
  case dark = 4
  case darkest = 5

  public var value: UInt8 {
    return UInt8(rawValue)
  }
}

/// Label types.
public enum NiimLabelType: Int, Sendable {
  case gapLabel = 1
  case blackMarkLabel = 2
  case continuousLabel = 3
  case transparentLabel = 5

  public var value: UInt8 {
    return UInt8(rawValue)
  }
}

/// Connection state for the printer.
public enum NiimConnectionState: Sendable, Equatable {
  case disconnected
  case connecting
  case connected
  case printing
  case error(Error)
  
  public static func ==(lhs: NiimConnectionState, rhs: NiimConnectionState) -> Bool {
    switch (lhs, rhs) {
    case (.disconnected, .disconnected):
      return true
    case (.connecting, .connecting):
      return true
    case (.connected, .connected):
      return true
    case (.printing, .printing):
      return true
    case (.error(let lhsErr), .error(let rhsErr)):
      return lhsErr.localizedDescription == rhsErr.localizedDescription
    default:
      return false
    }
  }
}

/// Errors that can occur during printer operations.
public enum NiimPrinterError: Error, Sendable {
  case notConnected
  case connectionFailed(String)
  case bluetoothUnavailable
  case deviceNotFound
  case communicationError(String)
  case invalidResponse
  case printFailed(String)
  case imageProcessingError(String)
  case imageTooWide(width: Int, maxWidth: Int)
  case timeout
  case cancelled
}

extension NiimPrinterError: LocalizedError {
  public var errorDescription: String? {
    switch self {
    case .notConnected:
      return "Printer is not connected"
    case .connectionFailed(let reason):
      return "Connection failed: \(reason)"
    case .bluetoothUnavailable:
      return "Bluetooth is not available"
    case .deviceNotFound:
      return "Printer device not found"
    case .communicationError(let reason):
      return "Communication error: \(reason)"
    case .invalidResponse:
      return "Invalid response from printer"
    case .printFailed(let reason):
      return "Print failed: \(reason)"
    case .imageProcessingError(let reason):
      return "Image processing error: \(reason)"
    case .imageTooWide(let width, let maxWidth):
      return "Image width (\(width)px) exceeds maximum (\(maxWidth)px)"
    case .timeout:
      return "Operation timed out"
    case .cancelled:
      return "Operation was cancelled"
    }
  }
}
