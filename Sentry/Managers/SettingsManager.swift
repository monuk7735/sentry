//
//  SettingsManager.swift
//  Sentry
//
//  Created by Monu Kumar on 29/05/26.
//

import Foundation
import Combine
import SwiftUI
import ServiceManagement

class SettingsManager: ObservableObject {
    
    enum LockBehavior: String, CaseIterable, Identifiable {
        case custom = "custom"
        case system = "system"
        
        var id: String { self.rawValue }
        
        var displayName: String {
            switch self {
            case .custom: return "Custom Overlay Lock"
            case .system: return "macOS Lock Screen"
            }
        }
    }
    
    static let shared = SettingsManager()
    
    @AppStorage("lockBehavior") var lockBehavior: LockBehavior = .custom
    @AppStorage("showClockWidget") var showClockWidget: Bool = true
    @AppStorage("cliShowTitleBar") var cliShowTitleBar: Bool = true
    @AppStorage("cliLineLimit") var cliLineLimit: Int = 10
    @AppStorage("screensaverVideoPath") private var screensaverVideoPath: String = ""
    
    @AppStorage("caffeinePreventSystemSleep") var caffeinePreventSystemSleep: Bool = true
    
    @Published var selectedTab: SettingsTab = .shortcuts
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    
    private(set) var screensaverVideoURL: URL?
    private(set) var screensaverPosterImage: CGImage?

    private init() {
        if !screensaverVideoPath.isEmpty,
           FileManager.default.fileExists(atPath: screensaverVideoPath) {
            let url = URL(fileURLWithPath: screensaverVideoPath)
            screensaverVideoURL = url
            loadOrGeneratePoster(for: url)
        }
    }

    private func loadOrGeneratePoster(for videoURL: URL) {
        Task.detached(priority: .utility) {
            let cgImage = ScreensaverVideoHelper.loadCachedPoster(for: videoURL)
                ?? ScreensaverVideoHelper.extractPosterFrame(from: videoURL)
            await MainActor.run {
                if self.screensaverVideoURL == videoURL {
                    self.screensaverPosterImage = cgImage
                }
            }
        }
    }

    @MainActor
    func importScreensaverVideo(from source: URL) async throws {
        let result = try await ScreensaverVideoHelper.importVideo(from: source)
        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverVideoURL = result.videoURL
        screensaverPosterImage = result.poster
        screensaverVideoPath = result.videoURL.path
        if let previousURL {
            ScreensaverVideoHelper.removeFiles(for: previousURL)
        }
        ScreensaverVideoHelper.pruneOrphanedFiles(keeping: result.videoURL)
    }

    func removeScreensaverVideo() {
        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverVideoURL = nil
        screensaverPosterImage = nil
        screensaverVideoPath = ""
        if let previousURL {
            ScreensaverVideoHelper.removeFiles(for: previousURL)
        }
    }

    var launchAtLoginRequiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    func refreshLaunchAtLoginStatus() {
        let isEnabled = SMAppService.mainApp.status == .enabled
        if launchAtLogin != isEnabled {
            launchAtLogin = isEnabled
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            // Fall through to sync published state with actual system status
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
