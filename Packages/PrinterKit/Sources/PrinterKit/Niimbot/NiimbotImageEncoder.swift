//
//  NiimbotImageEncoder.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

import CoreGraphics
import Foundation

enum NiimbotImageEncoder {
  static func encodeImage(_ image: CGImage) -> [NiimbotPacket] {
    var packets: [NiimbotPacket] = []
    
    // Convert to grayscale and invert
    guard let invertedImage = createInvertedBitmapImage(from: image) else {
      return packets
    }
    
    let width = invertedImage.width
    let height = invertedImage.height
    let bytesPerRow = invertedImage.bytesPerRow
    
    guard let data = invertedImage.dataProvider?.data,
          let pixelData = CFDataGetBytePtr(data)
    else {
      return packets
    }
    
    for y in 0..<height {
      var lineData = Data()
      var bitString = ""
      
      // Extract pixel data for this line
      for x in 0..<width {
        let pixelIndex = y * bytesPerRow + x
        let pixelValue = pixelData[pixelIndex]
        // Convert to 1-bit: 0 for black, 1 for white
        bitString += pixelValue == 0 ? "0" : "1"
      }
      
      // Pad to byte boundary if needed
      while bitString.count % 8 != 0 {
        bitString += "0"
      }
      
      // Convert bit string to bytes
      for i in stride(from: 0, to: bitString.count, by: 8) {
        let byteString = String(
          bitString[
            bitString.index(
              bitString.startIndex,
              offsetBy:
                i
            )..<bitString.index(bitString.startIndex, offsetBy: min(i + 8, bitString.count))
          ]
        )
        if let byteValue = UInt8(byteString, radix: 2) {
          lineData.append(byteValue)
        }
      }
      
      // Create header: struct.pack(">H3BB", y, *counts, 1)
      // >H = big-endian UInt16 (y coordinate)
      // 3B = three UInt8 values (counts - always 0,0,0)
      // B = one UInt8 value (always 1)
      var header = Data()
      header.append(contentsOf: withUnsafeBytes(of: UInt16(y).bigEndian) { Data($0) })
      header.append(contentsOf: [0, 0, 0, 1])  // counts (0,0,0) + final 1
      
      // Create packet
      let packetData = header + lineData
      let packet = NiimbotPacket(type: 0x85, data: packetData)
      packets.append(packet)
    }
    
    return packets
  }
  
  // Helper function to create inverted 1-bit bitmap
  static func createInvertedBitmapImage(from image: CGImage) -> CGImage? {
    let width = image.width
    let height = image.height
    
    // Create grayscale color space
    guard let colorSpace = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else {
      return nil
    }
    
    // Create bitmap context for grayscale
    guard
      let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.none.rawValue
      )
    else {
      return nil
    }
    
    // Draw the image into grayscale context
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    
    // Get pixel data
    guard let data = context.data else { return nil }
    let pixelData = data.bindMemory(to: UInt8.self, capacity: width * height)
    
    // Create inverted 1-bit bitmap context
    guard
      let bitmapContext = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.none.rawValue
      )
    else {
      return nil
    }
    
    guard let bitmapData = bitmapContext.data else { return nil }
    let bitmapPixelData = bitmapData.bindMemory(to: UInt8.self, capacity: width * height)
    
    // Invert and convert to 1-bit
    for i in 0..<(width * height) {
      let invertedValue = 255 - pixelData[i]
      // Convert to 1-bit: < 128 = black (0), >= 128 = white (255)
      bitmapPixelData[i] = invertedValue < 128 ? 0 : 255
    }
    
    return bitmapContext.makeImage()
  }
}
