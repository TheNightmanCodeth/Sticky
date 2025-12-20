//
//  ContentView.swift
//  Sticky
//
//  Created by Joe Diragi on 12/20/25.
//

import PrinterKit
import SwiftUI
import SwiftData

struct ContentView: View {
  @StateObject private var printer = NiimPrinterClient(model: .b1)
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
                if case .connected = printer.connectionState {
                    printSection
                }
                
                Spacer()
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
            
            if let info = printer.printerInfo {
                Text("Battery: \(info.batteryPercentage)%")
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
                if isLoading && printer.connectionState == .disconnected {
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
            
            Button(action: { printer.disconnect() }) {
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
        switch printer.connectionState {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .printing: return "Printing..."
        case .error(let error): return "Error: \(error.localizedDescription)"
        }
    }
    
    private var statusColor: Color {
        switch printer.connectionState {
        case .disconnected: return .gray
        case .connecting: return .yellow
        case .connected: return .green
        case .printing: return .blue
        case .error: return .red
        }
    }
    
    // MARK: - Actions
    
    private func scan() async {
        isLoading = true
        statusMessage = "Scanning..."
        
        defer {
            isLoading = false
        }
        
        do {
            discoveredPrinters = try await printer.scan(timeout: 5.0)
            statusMessage = "Found \(discoveredPrinters.count) printer(s)"
        } catch {
            statusMessage = "Scan failed: \(error.localizedDescription)"
        }
    }
    
    private func connect(to printerDevice: NiimDiscoveredPrinter) async {
        isLoading = true
        statusMessage = "Connecting to \(printerDevice.name)..."
        
        defer {
            isLoading = false
        }
        
        do {
            try await printer.connect(to: printerDevice)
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
            try await printer.print(
                image: image,
                density: .medium,
                quantity: 1
            )
            statusMessage = "Print completed!"
        } catch {
            statusMessage = "Print failed: \(error.localizedDescription)"
        }
    }
    
    private func createTestImage() -> UIImage? {
        let size = CGSize(width: 240, height: 120)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
        defer { UIGraphicsEndImageContext() }
        
        guard let context = UIGraphicsGetCurrentContext() else { return nil }
        
        // White background
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        
        // Black border
        context.setStrokeColor(UIColor.black.cgColor)
        context.setLineWidth(2)
        context.stroke(CGRect(x: 1, y: 1, width: size.width - 2, height: size.height - 2))
        
        // Text
        let text = "Hello NiimPrint!"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 18),
            .foregroundColor: UIColor.black
        ]
        
        let textSize = text.size(withAttributes: attributes)
        let textRect = CGRect(
            x: (size.width - textSize.width) / 2,
            y: (size.height - textSize.height) / 2,
            width: textSize.width,
            height: textSize.height
        )
        
        text.draw(in: textRect, withAttributes: attributes)
        
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}

//struct ContentView: View {
//    @Environment(\.modelContext) private var modelContext
//    @Query private var items: [Item]
//
//    var body: some View {
//        NavigationSplitView {
//            List {
//                ForEach(items) { item in
//                    NavigationLink {
//                        Text("Item at \(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))")
//                    } label: {
//                        Text(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))
//                    }
//                }
//                .onDelete(perform: deleteItems)
//            }
//#if os(macOS)
//            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
//#endif
//            .toolbar {
//#if os(iOS)
//                ToolbarItem(placement: .navigationBarTrailing) {
//                    EditButton()
//                }
//#endif
//                ToolbarItem {
//                    Button(action: addItem) {
//                        Label("Add Item", systemImage: "plus")
//                    }
//                }
//            }
//        } detail: {
//            Text("Select an item")
//        }
//    }
//
//    private func addItem() {
//        withAnimation {
//            let newItem = Item(timestamp: Date())
//            modelContext.insert(newItem)
//        }
//    }
//
//    private func deleteItems(offsets: IndexSet) {
//        withAnimation {
//            for index in offsets {
//                modelContext.delete(items[index])
//            }
//        }
//    }
//}
//
//#Preview {
//    ContentView()
//        .modelContainer(for: Item.self, inMemory: true)
//}
