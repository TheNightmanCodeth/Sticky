//
//  NiimbotTypes.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/21/25.
//

/// Used to query device information
public enum NiimbotInfo: UInt8, CaseIterable {
  case density = 0x01
  case printSpeed = 0x02
  case labelType = 0x03
  case languageType = 0x06
  case autoShutdownTime = 0x07
  case deviceType = 0x08
  case softwareVersion = 0x09
  case battery = 0x0A
  case deviceSerial = 0x0B
  case hardwareVersion = 0x0C
}

public enum NiimbotRequestCode: UInt8 {
  case getInfo = 0x40  // 64
  case getRFID = 0x1A  // 26
  case heartbeat = 0xDC  // 220
  case setLabelType = 0x23  // 35
  case setLabelDensity = 0x21  // 33
  case startPrint = 0x01  // 1
  case endPrint = 0xF3  // 243
  case startPagePrint = 0x03  // 3
  case endPagePrint = 0xE3  // 227
  case allowPrintClear = 0x20  // 32
  case setDimension = 0x13  // 19
  case setQuantity = 0x15  // 21
  case getPrintStatus = 0xA3  // 168
}
