//
//  SettingsWindowController.swift
//  Sentry
//
//  Created by Monu Kumar on 12/03/26.
//

import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {

    convenience init() {
        let fixedWidth: CGFloat = 680
        let targetScreen = NSScreen.main ?? NSScreen.screens.first
        let screenAspectRatio: CGFloat = {
            guard let frame = targetScreen?.frame, frame.height > 0 else {
                return 16.0 / 9.0
            }
            return frame.width / frame.height
        }()
        let previewWidth = fixedWidth - 100 // 36*2 outer + 14*2 card padding
        let previewHeight = previewWidth / screenAspectRatio
        let desiredHeight = ceil(previewHeight + 300)
        let maxVisibleHeight = (targetScreen?.visibleFrame.height ?? 900) - 80
        let windowHeight = max(480, min(desiredHeight, maxVisibleHeight))

        let hostingController = NSHostingController(rootView: SettingsView())
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: fixedWidth, height: windowHeight),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        window.title = "Sentry Settings"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: fixedWidth, height: windowHeight))
        window.center()

        self.init(window: window)
    }

    func show() {
        window?.center()
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
    }
    
    func closeWindow() {
        window?.close()
    }
}

final class SettingsWindowManager {
    static let shared = SettingsWindowManager()
    
    private var controller: SettingsWindowController?
    
    private init() {}
    
    func show(tab: SettingsTab = .shortcuts) {
        DispatchQueue.main.async {
            SettingsManager.shared.selectedTab = tab
            if self.controller == nil {
                self.controller = SettingsWindowController()
            }
            self.controller?.show()
        }
    }
    
    func close() {
        DispatchQueue.main.async {
            self.controller?.closeWindow()
        }
    }
}
