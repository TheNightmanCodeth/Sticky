//
//  NiimbotImageEncoder.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

public struct Bitmap {
  let data: [[Bool]]
  let height: Int
  let width: Int
}

public enum ImageEncoder {
  public static func encodeImageToPackets(image: Bitmap) -> [NiimbotPacket] {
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
    let paddedBitString = bitString.padding(
      toLength: paddedToBytes * 8, withPad: "0", startingAt: 0)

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
