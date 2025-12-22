//import CoreGraphics
//import Foundation
//
////#if canImport(UIKit)
////  import UIKit
////  public typealias NiimImage = UIImage
////#elseif canImport(AppKit)
////  import AppKit
////  public typealias NiimImage = NSImage
////#endif
//
//public typealias NiimImage = CGImage
//
///// Encodes images for NIIM printer protocol.
//public struct NiimImageEncoder: Sendable {
//
//  // MARK: - Properties
//
//  private let model: NiimPrinterModel
//
//  // MARK: - Initialization
//
//  /// Creates an encoder for the specified printer model.
//  /// - Parameter model: The printer model
//  public init(model: NiimPrinterModel) {
//    self.model = model
//  }
//
//  // MARK: - Public Methods
//
//  /// Encodes an image as print line packets.
//  /// - Parameters:
//  ///   - image: The image to encode
//  ///   - rotate: Rotation angle (0, 90, 180, 270)
//  /// - Returns: Array of packets to send to the printer
//  /// - Throws: NiimPrinterError if encoding fails
//  public func encode(image: NiimImage, rotate: Int = 0) throws -> (
//    packets: [NiimPacket], width: Int, height: Int
//  ) {
//    // Get CGImage
//    guard let cgImage = getCGImage(from: image, rotate: rotate) else {
//      throw NiimPrinterError.imageProcessingError("Failed to get CGImage from image")
//    }
//
//    // Validate width
//    if cgImage.width > model.maxWidth {
//      throw NiimPrinterError.imageTooWide(width: cgImage.width, maxWidth: model.maxWidth)
//    }
//
//    // Convert to 1-bit bitmap
//    let bitmapData = try convertToMonochrome(cgImage: cgImage)
//
//    // Create packets for each line
//    var packets: [NiimPacket] = []
//    let width = cgImage.width
//    let height = cgImage.height
//    let bytesPerRow = (width + 7) / 8
//
//    for y in 0..<height {
//      let lineStart = y * bytesPerRow
//      let lineEnd = lineStart + bytesPerRow
//      let lineData = Array(bitmapData[lineStart..<lineEnd])
//
//      let packet = createPrintLinePacket(lineIndex: y, lineData: lineData)
//      packets.append(packet)
//    }
//
//    return (packets, width, height)
//  }
//
////  /// Encodes raw PNG data as print line packets.
////  /// - Parameters:
////  ///   - pngData: PNG image data
////  ///   - rotate: Rotation angle (0, 90, 180, 270)
////  /// - Returns: Array of packets to send to the printer
////  /// - Throws: NiimPrinterError if encoding fails
////  public func encode(pngData: Data, rotate: Int = 0) throws -> (
////    packets: [NiimPacket], width: Int, height: Int
////  ) {
////    #if canImport(UIKit)
////      guard let image = UIImage(data: pngData) else {
////        throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
////      }
////    #elseif canImport(AppKit)
////      guard let image = NSImage(data: pngData) else {
////        throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
////      }
////    #endif
////
////    return try encode(image: image, rotate: rotate)
////  }
//
//  // MARK: - Private Methods
//
//  private func getCGImage(from image: NiimImage, rotate: Int) -> CGImage? {
////    #if canImport(UIKit)
////      var cgImage = image.cgImage
////    #elseif canImport(AppKit)
////      var cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
////    #endif
//
////    guard let sourceImage = cgImage else { return nil }
//
//    // Apply rotation if needed
//    if rotate != 0 {
//      return rotateImage(image, degrees: rotate)
//    }
//
//    return image
//  }
//
//  private func rotateImage(_ image: CGImage, degrees: Int) -> CGImage? {
//    let radians = CGFloat(degrees) * .pi / 180.0
//
//    let width = image.width
//    let height = image.height
//
//    var newWidth = width
//    var newHeight = height
//
//    if degrees == 90 || degrees == 270 {
//      newWidth = height
//      newHeight = width
//    }
//
//    guard let colorSpace = image.colorSpace,
//      let context = CGContext(
//        data: nil,
//        width: newWidth,
//        height: newHeight,
//        bitsPerComponent: image.bitsPerComponent,
//        bytesPerRow: 0,
//        space: colorSpace,
//        bitmapInfo: image.bitmapInfo.rawValue
//      )
//    else {
//      return nil
//    }
//
//    context.translateBy(x: CGFloat(newWidth) / 2, y: CGFloat(newHeight) / 2)
//    context.rotate(by: radians)
//    context.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)
//    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
//
//    return context.makeImage()
//  }
//
//  private func convertToMonochrome(cgImage: CGImage) throws -> [UInt8] {
//    let width = cgImage.width
//    let height = cgImage.height
//    let bytesPerRow = (width + 7) / 8
//
//    // Create grayscale context
//    guard
//      let context = CGContext(
//        data: nil,
//        width: width,
//        height: height,
//        bitsPerComponent: 8,
//        bytesPerRow: width,
//        space: CGColorSpaceCreateDeviceGray(),
//        bitmapInfo: CGImageAlphaInfo.none.rawValue
//      )
//    else {
//      throw NiimPrinterError.imageProcessingError("Failed to create grayscale context")
//    }
//
//    // Draw image
//    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
//
//    guard let data = context.data else {
//      throw NiimPrinterError.imageProcessingError("Failed to get pixel data")
//    }
//
//    let pixels = data.bindMemory(to: UInt8.self, capacity: width * height)
//
//    // Convert to 1-bit bitmap (packed bits, MSB first)
//    // Note: NIIM printers expect black = 1, white = 0
//    var bitmap = [UInt8](repeating: 0, count: bytesPerRow * height)
//
//    for y in 0..<height {
//      for x in 0..<width {
//        let pixelIndex = y * width + x
//        let gray = pixels[pixelIndex]
//
//        // Threshold: < 128 = black (1), >= 128 = white (0)
//        if gray < 128 {
//          let byteIndex = y * bytesPerRow + x / 8
//          let bitIndex = 7 - (x % 8)  // MSB first
//          bitmap[byteIndex] |= (1 << bitIndex)
//        }
//      }
//    }
//
//    return bitmap
//  }
//
//  private func createPrintLinePacket(lineIndex: Int, lineData: [UInt8]) -> NiimPacket {
//    var packetData = Data()
//
//    // Line index (2 bytes, big endian)
//    packetData.append(UInt8((lineIndex >> 8) & 0xFF))
//    packetData.append(UInt8(lineIndex & 0xFF))
//
//    // Use simple bitmap encoding (not run-length for now)
//    packetData.append(contentsOf: lineData)
//
//    let command: UInt8 =
//      model.usesLegacyPrintLine
//      ? NiimRequestCode.printBitmapLegacy.rawValue : NiimRequestCode.printBitmap.rawValue
//
//    return NiimPacket(command: command, data: packetData)
//  }
//}
//
//// MARK: - Run-Length Encoding (Optional Optimization)
//
//extension NiimImageEncoder {
//
//  /// Encodes a line using run-length encoding for compression.
//  /// - Parameter lineData: The raw bitmap line data
//  /// - Returns: RLE-encoded data or nil if RLE is not beneficial
//  private func runLengthEncode(lineData: [UInt8]) -> Data? {
//    var encoded = Data()
//    var i = 0
//
//    while i < lineData.count * 8 {
//      // Count consecutive bits of the same value
//      let startBit = getBit(in: lineData, at: i)
//      var count = 1
//
//      while i + count < lineData.count * 8 && count < 127 {
//        if getBit(in: lineData, at: i + count) == startBit {
//          count += 1
//        } else {
//          break
//        }
//      }
//
//      // Encode: high bit = color (0=white, 1=black), lower 7 bits = count
//      let encodedByte = (startBit ? 0x80 : 0x00) | UInt8(count)
//      encoded.append(encodedByte)
//
//      i += count
//    }
//
//    // Only use RLE if it's actually smaller
//    if encoded.count < lineData.count {
//      return encoded
//    }
//
//    return nil
//  }
//
//  private func getBit(in data: [UInt8], at index: Int) -> Bool {
//    let byteIndex = index / 8
//    let bitIndex = 7 - (index % 8)
//    return (data[byteIndex] & (1 << bitIndex)) != 0
//  }
//}
