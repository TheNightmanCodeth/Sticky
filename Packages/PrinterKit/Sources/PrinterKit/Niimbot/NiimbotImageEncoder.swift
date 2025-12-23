//
//  NiimbotImageEncoder.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

import Foundation
import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

public struct Bitmap {
  let data: [[Bool]]
  let height: Int
  let width: Int
}

public enum ImageEncoder {
  public static  func encodeImageToPackets(image: Bitmap) -> [NiimbotPacket] {
    var rows: [NiimbotPacket] = []
    for (y, row) in image.data.enumerated() {
      let str = row.map { $0 ? "1" : "0" }.joined()
      let bytesNeeded = Int(ceil(Double(image.width) / 8.0))
      let lineData = bitStringToBytes(str, paddedToBytes: bytesNeeded)
      let header = {
        var data = Data()
        let val1 = UInt16(y).bigEndian
        withUnsafeBytes(of: val1) { bytes in
          data.append(contentsOf: bytes)
        }

        data.append(UInt8(0))
        data.append(UInt8(0))
        data.append(UInt8(0))
        data.append(UInt8(1))
        return data
      }()
      var packetData = header
      packetData.append(lineData)
      rows.append(.init(type: 0x85, data: packetData))
    }
    return rows
  }
  
  public static func bitStringToBytes(_ bitString: String, paddedToBytes: Int) -> Data {
    var data = Data()
    let paddedBitString = bitString.padding(toLength: paddedToBytes * 8, withPad: "0", startingAt: 0)

    for i in stride(from: 0, to: paddedBitString.count, by: 8) {
      let endIndex = min(i + 8, paddedBitString.count)
      let byteString = String(
        paddedBitString[
          paddedBitString.index(
            paddedBitString.startIndex,
            offsetBy: i
          )..<paddedBitString.index(paddedBitString.startIndex, offsetBy: endIndex)
        ]
      )

      if let byteValue = UInt8(byteString, radix: 2) {
        data.append(byteValue)
      }
    }
    return data
  }
}


extension CGImage {
  func asBitmap() -> Bitmap {
    var bitmapData: [[Bool]] = []
    let bmp = self.dataProvider!.data
    let data: UnsafePointer<UInt8> = CFDataGetBytePtr(bmp)

    let bytesPerPixel = self.bitsPerPixel / self.bitsPerComponent
    for y in 0..<height {
      var row: [Bool] = []
      for x in 0..<width {
        let offset = y * bytesPerRow + x * bytesPerPixel
        var isBlack = false
        for c in 0..<bytesPerPixel {
          isBlack = isBlack || data[offset + c] != 255
        }
        row.append(isBlack)
      }
      bitmapData.append(row)
    }

    return Bitmap(data: bitmapData, height: self.height, width: self.width)
  }

  func rescale(by scale: CGFloat) -> CGImage? {
    guard scale != 1.0 else { return self }
    let newWidth = CGFloat(width) / scale
    let newHeight = CGFloat(height) / scale

    let bitmapInfo = self.bitmapInfo
    let colorSpace = self.colorSpace

    guard
      let context = CGContext(
        data: nil,
        width: Int(newWidth),
        height: Int(newHeight),
        bitsPerComponent: self.bitsPerComponent,
        bytesPerRow: self.bytesPerRow,
        space: colorSpace!,
        bitmapInfo: bitmapInfo.rawValue
      )
    else { return nil }
    context.draw(self, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
    return context.makeImage()
  }

  var monochrome: CGImage? {
    let inputImage = CIImage(cgImage: self)
    let controlFilter = CIFilter.colorControls()
    controlFilter.inputImage = inputImage
    controlFilter.saturation = 0.0
    controlFilter.contrast = 1.0
    let thresholdFilter = CIFilter.colorThreshold()
    thresholdFilter.inputImage = controlFilter.outputImage
    thresholdFilter.threshold = 0.25
    let filteredImage = thresholdFilter.outputImage!
    let context = CIContext()
    let cgImage = context.createCGImage(filteredImage, from: filteredImage.extent)!
    return cgImage
  }

  func roatatedBy90() -> CGImage? {
    let rotatedSize = CGSize(width: height, height: width)
    let colorSpace = colorSpace ?? CGColorSpaceCreateDeviceRGB()
    guard
      let context = CGContext(
        data: nil,
        width: Int(rotatedSize.width),
        height: Int(rotatedSize.height),
        bitsPerComponent: bitsPerComponent,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: bitmapInfo.rawValue
      )
    else { return nil }

    // Rotate the context 90 degrees clockwise
    context.translateBy(x: rotatedSize.width / 2, y: rotatedSize.height / 2)
    context.rotate(by: .pi / 2)
    context.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)

    // Draw the image in the transformed context
    context.draw(self, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
    return context.makeImage()
  }
}


// MARK: - Old AI gen that didn't work but might have something useful in it idk

//
//#if canImport(UIKit)
//import UIKit
//public typealias NiimImage = UIImage
//#elseif canImport(AppKit)
//import AppKit
//public typealias NiimImage = NSImage
//#endif
//
///// Encodes images for NIIM printer protocol.
//public struct NiimImageEncoder: Sendable {
//    
//    // MARK: - Properties
//    
//    private let model: NiimPrinterModel
//    
//    // MARK: - Initialization
//    
//    /// Creates an encoder for the specified printer model.
//    /// - Parameter model: The printer model
//    public init(model: NiimPrinterModel) {
//        self.model = model
//    }
//    
//    // MARK: - Public Methods
//    
//    /// Encodes an image as print line packets.
//    /// - Parameters:
//    ///   - image: The image to encode
//    ///   - rotate: Rotation angle (0, 90, 180, 270)
//    /// - Returns: Array of packets to send to the printer
//    /// - Throws: NiimPrinterError if encoding fails
//    public func encode(image: NiimImage, rotate: Int = 0) throws(NiimPrinterError) -> (packets: [NiimbotPacket], width: Int, height: Int) {
//        // Get CGImage
//        guard let cgImage = getCGImage(from: image, rotate: rotate) else {
//            throw NiimPrinterError.imageProcessingError("Failed to get CGImage from image")
//        }
//        
//        // Validate width
//        if cgImage.width > model.maxWidth {
//            throw NiimPrinterError.imageTooWide(width: cgImage.width, maxWidth: model.maxWidth)
//        }
//        
//        // Convert to 1-bit bitmap
//        let bitmapData = try convertToMonochrome(cgImage: cgImage)
//        
//        // Create packets for each line
//        var packets: [NiimbotPacket] = []
//        let width = cgImage.width
//        let height = cgImage.height
//        let bytesPerRow = (width + 7) / 8
//        
//        for y in 0..<height {
//            let lineStart = y * bytesPerRow
//            let lineEnd = lineStart + bytesPerRow
//            let lineData = Array(bitmapData[lineStart..<lineEnd])
//            
//            let packet = createPrintLinePacket(lineIndex: y, lineData: lineData)
//            packets.append(packet)
//        }
//        
//        return (packets, width, height)
//    }
//    
//    /// Encodes raw PNG data as print line packets.
//    /// - Parameters:
//    ///   - pngData: PNG image data
//    ///   - rotate: Rotation angle (0, 90, 180, 270)
//    /// - Returns: Array of packets to send to the printer
//    /// - Throws: NiimPrinterError if encoding fails
//    public func encode(pngData: Data, rotate: Int = 0) throws(NiimPrinterError) -> (packets: [NiimbotPacket], width: Int, height: Int) {
//        #if canImport(UIKit)
//        guard let image = UIImage(data: pngData) else {
//            throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
//        }
//        #elseif canImport(AppKit)
//        guard let image = NSImage(data: pngData) else {
//            throw NiimPrinterError.imageProcessingError("Failed to create image from PNG data")
//        }
//        #endif
//        
//        return try encode(image: image, rotate: rotate)
//    }
//    
//    // MARK: - Private Methods
//    
//    private func getCGImage(from image: NiimImage, rotate: Int) -> CGImage? {
//        #if canImport(UIKit)
//        var cgImage = image.cgImage
//        #elseif canImport(AppKit)
//        var cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
//        #endif
//        
//        guard let sourceImage = cgImage else { return nil }
//        
//        // Apply rotation if needed
//        if rotate != 0 {
//            cgImage = rotateImage(sourceImage, degrees: rotate)
//        }
//        
//        return cgImage
//    }
//    
//    private func rotateImage(_ image: CGImage, degrees: Int) -> CGImage? {
//        let radians = CGFloat(degrees) * .pi / 180.0
//        
//        let width = image.width
//        let height = image.height
//        
//        var newWidth = width
//        var newHeight = height
//        
//        if degrees == 90 || degrees == 270 {
//            newWidth = height
//            newHeight = width
//        }
//        
//        guard let colorSpace = image.colorSpace,
//              let context = CGContext(
//                data: nil,
//                width: newWidth,
//                height: newHeight,
//                bitsPerComponent: image.bitsPerComponent,
//                bytesPerRow: 0,
//                space: colorSpace,
//                bitmapInfo: image.bitmapInfo.rawValue
//              ) else {
//            return nil
//        }
//        
//        context.translateBy(x: CGFloat(newWidth) / 2, y: CGFloat(newHeight) / 2)
//        context.rotate(by: radians)
//        context.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)
//        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
//        
//        return context.makeImage()
//    }
//    
//    private func convertToMonochrome(cgImage: CGImage) throws(NiimPrinterError) -> [UInt8] {
//        let width = cgImage.width
//        let height = cgImage.height
//        let bytesPerRow = (width + 7) / 8
//        
//        // Create grayscale context
//        guard let context = CGContext(
//            data: nil,
//            width: width,
//            height: height,
//            bitsPerComponent: 8,
//            bytesPerRow: width,
//            space: CGColorSpaceCreateDeviceGray(),
//            bitmapInfo: CGImageAlphaInfo.none.rawValue
//        ) else {
//            throw NiimPrinterError.imageProcessingError("Failed to create grayscale context")
//        }
//        
//        // Draw image
//        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
//        
//        guard let data = context.data else {
//            throw NiimPrinterError.imageProcessingError("Failed to get pixel data")
//        }
//        
//        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height)
//        
//        // Convert to 1-bit bitmap (packed bits, MSB first)
//        // Note: NIIM printers expect black = 1, white = 0
//        var bitmap = [UInt8](repeating: 0, count: bytesPerRow * height)
//        
//        for y in 0..<height {
//            for x in 0..<width {
//                let pixelIndex = y * width + x
//                let gray = pixels[pixelIndex]
//                
//                // Threshold: < 128 = black (1), >= 128 = white (0)
//                if gray < 128 {
//                    let byteIndex = y * bytesPerRow + x / 8
//                    let bitIndex = 7 - (x % 8)  // MSB first
//                    bitmap[byteIndex] |= (1 << bitIndex)
//                }
//            }
//        }
//        
//        return bitmap
//    }
//    
//    private func createPrintLinePacket(lineIndex: Int, lineData: [UInt8]) -> NiimbotPacket {
//        var packetData = Data()
//        
//        // Line index (2 bytes, big endian)
//        packetData.append(UInt8((lineIndex >> 8) & 0xFF))
//        packetData.append(UInt8(lineIndex & 0xFF))
//        
//        // Use simple bitmap encoding (not run-length for now)
//        // Format: 0x00 (bitmap mode) followed by pixel data
//        packetData.append(0x00)
//        packetData.append(contentsOf: lineData)
//        
//        let command: UInt8 = model.usesLegacyPrintLine ?
//            NiimRequestCode.printBitmapLegacy.rawValue :
//            NiimRequestCode.printBitmap.rawValue
//        
//        return NiimbotPacket(type: command, data: packetData)
//    }
//}
//
//// MARK: - Run-Length Encoding (Optional Optimization)
//
//extension NiimImageEncoder {
//    
//    /// Encodes a line using run-length encoding for compression.
//    /// - Parameter lineData: The raw bitmap line data
//    /// - Returns: RLE-encoded data or nil if RLE is not beneficial
//    private func runLengthEncode(lineData: [UInt8]) -> Data? {
//        var encoded = Data()
//        var i = 0
//        
//        while i < lineData.count * 8 {
//            // Count consecutive bits of the same value
//            let startBit = getBit(in: lineData, at: i)
//            var count = 1
//            
//            while i + count < lineData.count * 8 && count < 127 {
//                if getBit(in: lineData, at: i + count) == startBit {
//                    count += 1
//                } else {
//                    break
//                }
//            }
//            
//            // Encode: high bit = color (0=white, 1=black), lower 7 bits = count
//            let encodedByte = (startBit ? 0x80 : 0x00) | UInt8(count)
//            encoded.append(encodedByte)
//            
//            i += count
//        }
//        
//        // Only use RLE if it's actually smaller
//        if encoded.count < lineData.count {
//            return encoded
//        }
//        
//        return nil
//    }
//    
//    private func getBit(in data: [UInt8], at index: Int) -> Bool {
//        let byteIndex = index / 8
//        let bitIndex = 7 - (index % 8)
//        return (data[byteIndex] & (1 << bitIndex)) != 0
//    }
//}

//import CoreGraphics
//import Foundation
//
//enum NiimbotImageEncoder {
//  static func encodeImage(_ image: CGImage) -> [NiimbotPacket] {
//    var packets: [NiimbotPacket] = []
//    
//    // Convert to grayscale and invert
//    guard let invertedImage = createInvertedBitmapImage(from: image) else {
//      return packets
//    }
//    
//    let width = invertedImage.width
//    let height = invertedImage.height
//    let bytesPerRow = invertedImage.bytesPerRow
//    
//    guard let data = invertedImage.dataProvider?.data,
//          let pixelData = CFDataGetBytePtr(data)
//    else {
//      return packets
//    }
//    
//    for y in 0..<height {
//      var lineData = Data()
//      var bitString = ""
//      
//      // Extract pixel data for this line
//      for x in 0..<width {
//        let pixelIndex = y * bytesPerRow + x
//        let pixelValue = pixelData[pixelIndex]
//        // Convert to 1-bit: 0 for black, 1 for white
//        bitString += pixelValue == 0 ? "0" : "1"
//      }
//      
//      // Pad to byte boundary if needed
//      while bitString.count % 8 != 0 {
//        bitString += "0"
//      }
//      
//      // Convert bit string to bytes
//      for i in stride(from: 0, to: bitString.count, by: 8) {
//        let byteString = String(
//          bitString[
//            bitString.index(
//              bitString.startIndex,
//              offsetBy:
//                i
//            )..<bitString.index(bitString.startIndex, offsetBy: min(i + 8, bitString.count))
//          ]
//        )
//        if let byteValue = UInt8(byteString, radix: 2) {
//          lineData.append(byteValue)
//        }
//      }
//      
//      // Create header: struct.pack(">H3BB", y, *counts, 1)
//      // >H = big-endian UInt16 (y coordinate)
//      // 3B = three UInt8 values (counts - always 0,0,0)
//      // B = one UInt8 value (always 1)
//      var header = Data()
//      header.append(contentsOf: withUnsafeBytes(of: UInt16(y).bigEndian) { Data($0) })
//      header.append(contentsOf: [0, 0, 0, 1])  // counts (0,0,0) + final 1
//      
//      // Create packet
//      let packetData = header + lineData
//      let packet = NiimbotPacket(type: 0x85, data: packetData)
//      packets.append(packet)
//    }
//    
//    return packets
//  }
//  
//  // Helper function to create inverted 1-bit bitmap
//  static func createInvertedBitmapImage(from image: CGImage) -> CGImage? {
//    let width = image.width
//    let height = image.height
//    
//    // Create grayscale color space
//    guard let colorSpace = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else {
//      return nil
//    }
//    
//    // Create bitmap context for grayscale
//    guard
//      let context = CGContext(
//        data: nil,
//        width: width,
//        height: height,
//        bitsPerComponent: 8,
//        bytesPerRow: width,
//        space: colorSpace,
//        bitmapInfo: CGImageAlphaInfo.none.rawValue
//      )
//    else {
//      return nil
//    }
//    
//    // Draw the image into grayscale context
//    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
//    
//    // Get pixel data
//    guard let data = context.data else { return nil }
//    let pixelData = data.bindMemory(to: UInt8.self, capacity: width * height)
//    
//    // Create inverted 1-bit bitmap context
//    guard
//      let bitmapContext = CGContext(
//        data: nil,
//        width: width,
//        height: height,
//        bitsPerComponent: 8,
//        bytesPerRow: width,
//        space: colorSpace,
//        bitmapInfo: CGImageAlphaInfo.none.rawValue
//      )
//    else {
//      return nil
//    }
//    
//    guard let bitmapData = bitmapContext.data else { return nil }
//    let bitmapPixelData = bitmapData.bindMemory(to: UInt8.self, capacity: width * height)
//    
//    // Invert and convert to 1-bit
//    for i in 0..<(width * height) {
//      let invertedValue = 255 - pixelData[i]
//      // Convert to 1-bit: < 128 = black (0), >= 128 = white (255)
//      bitmapPixelData[i] = invertedValue < 128 ? 0 : 255
//    }
//    
//    return bitmapContext.makeImage()
//  }
//}
