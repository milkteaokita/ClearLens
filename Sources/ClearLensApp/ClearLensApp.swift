import AppKit
import ClearLensCore
import SwiftUI

final class ClearLensAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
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
        WindowGroup(viewModel.t("app.window_title")) {
            ContentView(viewModel: viewModel)
                .environment(\.locale, viewModel.effectiveLanguage.locale)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1260, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(viewModel.t("app.menu.scan_clean")) {
                Button(viewModel.t("app.menu.rescan")) {
                    viewModel.startScan()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isScanning)

                Button(viewModel.t("app.menu.select_all_safe")) {
                    viewModel.selectAllSafe()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Button(viewModel.t("app.menu.clear_selection")) {
                    viewModel.clearSelection()
                }
                .disabled(viewModel.selectedItems.isEmpty)

                Divider()

                Button(viewModel.t("app.menu.toggle_inspector")) {
                    viewModel.isInspectorPresented.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Divider()

                Menu(viewModel.t("app.menu.language")) {
                    Button(viewModel.labelForLanguageOption(.system)) {
                        viewModel.selectedLanguage = .system
                    }
                    Divider()
                    ForEach(AppLanguage.concreteLanguages) { lang in
                        Button(lang.nativeDisplayName) {
                            viewModel.selectedLanguage = lang
                        }
                    }
                    Divider()
                    Button(viewModel.t("app.menu.system_language_settings")) {
                        viewModel.openSystemLanguageSettings()
                    }
                }

                Divider()

                Button(viewModel.t("app.menu.open_trash")) {
                    viewModel.openTrashInFinder()
                }

                Button(viewModel.t("app.menu.open_fda")) {
                    viewModel.openFullDiskAccessSettings()
                }
            }
        }

        Settings {
            SettingsView(viewModel: viewModel)
                .environment(\.locale, viewModel.effectiveLanguage.locale)
        }
    }
}
