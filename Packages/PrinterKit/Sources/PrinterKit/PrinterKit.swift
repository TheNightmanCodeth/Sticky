// The Swift Programming Language
// https://docs.swift.org/swift-book

public protocol PrinterTransport {
  func send(_ data: Data)
}
