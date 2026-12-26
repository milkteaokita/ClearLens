import AppKit
import ClearLensCore
import SwiftUI

final class ClearLensAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure normal foreground Dock app behavior even when launched via SwiftPM executable.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct ClearLensApp: App {
    @NSApplicationDelegateAdaptor(ClearLensAppDelegate.self) private var appDelegate
    @State private var viewModel = ScannerViewModel()

    var body: some Scene {
        WindowGroup("ClearLens — macOS「系統資料 / 其他」透視與清理") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1260, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("掃描與清理") {
                Button("重新掃描磁碟") {
                    viewModel.startScan()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isScanning)

                Button("勾選全部「安全可清」項目") {
                    viewModel.selectAllSafe()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Button("清除目前勾選") {
                    viewModel.clearSelection()
                }
                .disabled(viewModel.selectedItems.isEmpty)

                Divider()

                Button("切換右側詳細說明面板") {
                    viewModel.isInspectorPresented.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Divider()

                Button("開啟 Finder 垃圾桶") {
                    viewModel.openTrashInFinder()
                }

                Button("開啟「完整磁碟取用權限」設定") {
                    viewModel.openFullDiskAccessSettings()
                }
            }
        }
    }
}
