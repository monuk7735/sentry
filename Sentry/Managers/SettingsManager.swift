//
//  SettingsManager.swift
//  Sentry
//
//  Created by Monu Kumar on 29/05/26.
//

import Foundation
import Combine
import SwiftUI
import AVFoundation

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
    
    private init() {}

    var screensaverVideoURL: URL? {
        guard !screensaverVideoPath.isEmpty else { return nil }
        return URL(fileURLWithPath: screensaverVideoPath)
    }

    @MainActor
    func importScreensaverVideo(from source: URL) async throws {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { source.stopAccessingSecurityScopedResource() }
        }

        let asset = AVURLAsset(url: source)
        let isPlayable = try await asset.load(.isPlayable)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard isPlayable, !videoTracks.isEmpty else {
            throw NSError(domain: "Sentry.Screensaver", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Choose a video that macOS can play, such as an MP4 or MOV file."
            ])
        }

        let fileManager = FileManager.default
        let directory = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                            appropriateFor: nil, create: true)
            .appendingPathComponent("Sentry/Screensaver", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(source.pathExtension)
        try await Task.detached(priority: .userInitiated) {
            try FileManager.default.copyItem(at: source, to: destination)
        }.value

        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverVideoPath = destination.path
        if let previousURL {
            try? fileManager.removeItem(at: previousURL)
        }
    }

    func removeScreensaverVideo() {
        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverVideoPath = ""
        if let previousURL {
            try? FileManager.default.removeItem(at: previousURL)
        }
    }
}
