//
//  Logging.swift
//  PrinterKit
//
//  Created by Joe Diragi on 12/22/25.
//

@_exported public import OSLog

extension Logger {
  public static func niim(_ category: String) -> Logger {
    Logger(subsystem: "Niimbot", category: category)
  }
}
