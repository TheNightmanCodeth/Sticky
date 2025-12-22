//
//  ContentView.swift
//  Sticky
//
//  Created by Joe Diragi on 12/20/25.
//

import PrinterKit
import SwiftData
import SwiftUI

#if os(macOS)
  typealias UIImage = NSImage
//typealias UIGraphicsBeginImageContextWithOptions = NSGraphicsContext.
#endif

struct ContentView: View {
  @State private var printerClient: NiimPrintClient = .init()
  @State private var discoveredPrinters: [NiimDiscoveredPrinter] = []
  @State private var statusMessage = "Ready to scan"
  @State private var isLoading = false

  var body: some View {
    NavigationView {
      VStack(spacing: 20) {
        // Status
        statusSection

        // Scan button
        scanButton

        // Printer list
        if !discoveredPrinters.isEmpty {
          printerList
        }

        // Print button
        if case .connected = printerClient.transport.connectionState {
          printSection
        }

        Spacer()
      }
      .onChange(of: printerClient.transport.discoveredPrinters) {
        self.discoveredPrinters = printerClient.transport.discoveredPrinters
      }
      .onChange(of: printerClient.transport.connectionState) { _, connectionState in
        if case .connected = connectionState {
          Task {
            await printerClient.getInfo()
          }
        }
      }
      .onChange(of: printerClient.currentPrinterInfo.battery) {
        guard let battery = printerClient.currentPrinterInfo.battery else { return }
        self.statusMessage = "Battery: \(battery)"
      }
      .padding()
      .navigationTitle("NiimPrint Example")
    }
  }

  private var statusSection: some View {
    VStack {
      HStack {
        Circle()
          .fill(statusColor)
          .frame(width: 12, height: 12)
        Text(statusText)
          .font(.headline)
      }

      if let battery = printerClient.currentPrinterInfo.battery {
        Text("Battery: \(battery)%")
          .font(.caption)
          .foregroundColor(.secondary)
      }

      Text(statusMessage)
        .font(.caption)
        .foregroundColor(.secondary)
    }
    .padding()
    .background(Color.gray.opacity(0.1))
    .cornerRadius(10)
  }

  private var scanButton: some View {
    Button(action: { Task { await scan() } }) {
      HStack {
        if isLoading && printerClient.transport.connectionState == .disconnected {
          ProgressView()
            .scaleEffect(0.8)
        }
        Text("Scan for Printers")
      }
      .frame(maxWidth: .infinity)
      .padding()
      .background(Color.blue)
      .foregroundColor(.white)
      .cornerRadius(10)
    }
    .disabled(isLoading)
  }

  private var printerList: some View {
    VStack(alignment: .leading) {
      Text("Found Printers")
        .font(.headline)

      ForEach(discoveredPrinters) { printerDevice in
        Button(action: { Task { await connect(to: printerDevice) } }) {
          HStack {
            VStack(alignment: .leading) {
              Text(printerDevice.name)
                .font(.body)
              Text("Signal: \(printerDevice.rssi) dBm")
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
              .foregroundColor(.secondary)
          }
          .padding()
          .background(Color.gray.opacity(0.1))
          .cornerRadius(8)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private var printSection: some View {
    VStack(spacing: 10) {
      Button(action: { Task { await printTestLabel() } }) {
        HStack {
          if isLoading {
            ProgressView()
              .scaleEffect(0.8)
          }
          Text("Print Test Label")
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.green)
        .foregroundColor(.white)
        .cornerRadius(10)
      }
      .disabled(isLoading)

      Button(action: { printerClient.transport.disconnect() }) {
        Text("Disconnect")
          .frame(maxWidth: .infinity)
          .padding()
          .background(Color.red.opacity(0.1))
          .foregroundColor(.red)
          .cornerRadius(10)
      }
    }
  }

  private var statusText: String {
    switch printerClient.transport.connectionState {
    case .disconnected: return "Disconnected"
    case .connecting: return "Connecting..."
    case .connected: return "Connected"
    case .printing: return "Printing..."
    case .error(let error): return "Error: \(error.localizedDescription)"
    }
  }

  private var statusColor: Color {
    switch printerClient.transport.connectionState {
    case .disconnected: return .gray
    case .connecting: return .yellow
    case .connected: return .green
    case .printing: return .blue
    case .error: return .red
    }
  }

  // MARK: - Actions

  private func scan() async {
    statusMessage = "Scanning..."
    printerClient.transport.startScan()
  }

  private func connect(to printerDevice: NiimDiscoveredPrinter) async {
    isLoading = true
    statusMessage = "Connecting to \(printerDevice.name)..."

    defer {
      isLoading = false
    }

    do {
      try await printerClient.transport.connect(to: printerDevice)
      statusMessage = "Connected successfully"
    } catch {
      statusMessage = "Connection failed: \(error.localizedDescription)"
    }
  }

  private func printTestLabel() async {
    isLoading = true
    statusMessage = "Printing..."

    defer {
      isLoading = false
    }

    // Create a simple test image
    guard let image = createTestImage() else {
      statusMessage = "Failed to create test image"
      return
    }

    do {
      try await printerClient.printImage(image)
      statusMessage = "Print completed!"
    } catch {
      statusMessage = "Print failed: \(error.localizedDescription)"
    }
  }

  private func createTestImage() -> CGImage? {
    let renderer = ImageRenderer(content: TestImage())
    return renderer.cgImage
  }
}

struct TestImage: View {
  var body: some View {
    VStack {
      Spacer()
      Rectangle()
        .fill(.black)
        .frame(width: 374, height: 100)
      Text("The Game")
        .frame(width: 374, height: 100)
      Spacer()
    }
    .frame(width: 384, height: 384)
    .clipShape(Circle())
  }
}
