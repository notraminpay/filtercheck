import AppKit
import SwiftUI

final class FilterCheckAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ensure standard Dock + Menu Bar behavior even when launched via `swift run`
        NSApp.setActivationPolicy(.regular)
        if let icon = AppIconLoader.cachedImage {
            NSApp.applicationIconImage = icon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep app alive when Menu Bar companion is active
        return false
    }
}

@main
struct FilterCheckApp: App {
    @NSApplicationDelegateAdaptor(FilterCheckAppDelegate.self) private var appDelegate
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        Window("FilterCheck", id: "main") {
            MainWindowView(viewModel: viewModel)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 960, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra(
            isInserted: Binding(
                get: { viewModel.showMenuBarIcon },
                set: { viewModel.showMenuBarIcon = $0 }
            )
        ) {
            MenuBarPopoverView(viewModel: viewModel)
        } label: {
            MenuBarCamelIcon(color: viewModel.menuBarHealthColor)
        }
        .menuBarExtraStyle(.window)
    }
}
