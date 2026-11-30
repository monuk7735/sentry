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
import ImageIO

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
    
    private(set) var screensaverPosterImage: CGImage?

    private init() {
        if let videoURL = screensaverVideoURL {
            loadOrGeneratePoster(for: videoURL)
        }
    }

    var screensaverVideoURL: URL? {
        guard !screensaverVideoPath.isEmpty,
              FileManager.default.fileExists(atPath: screensaverVideoPath) else { return nil }
        return URL(fileURLWithPath: screensaverVideoPath)
    }

    private func posterURL(for videoURL: URL) -> URL {
        videoURL.deletingPathExtension().appendingPathExtension("poster.jpg")
    }

    private func loadOrGeneratePoster(for videoURL: URL) {
        let thumbURL = posterURL(for: videoURL)
        if let source = CGImageSourceCreateWithURL(thumbURL as CFURL, nil),
           let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            screensaverPosterImage = cgImage
            return
        }

        Task.detached(priority: .utility) {
            let cgImage = Self.extractPosterFrame(from: videoURL, savingTo: thumbURL)
            await MainActor.run {
                if self.screensaverVideoURL == videoURL {
                    self.screensaverPosterImage = cgImage
                }
            }
        }
    }

    nonisolated private static func extractPosterFrame(from videoURL: URL, savingTo thumbURL: URL) -> CGImage? {
        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .positiveInfinity
        guard let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil) else {
            return nil
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        if let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
            try? jpegData.write(to: thumbURL, options: .atomic)
        }
        return cgImage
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
        let thumbDestination = posterURL(for: destination)
        let poster = try await Task.detached(priority: .userInitiated) {
            try FileManager.default.copyItem(at: source, to: destination)
            return Self.extractPosterFrame(from: destination, savingTo: thumbDestination)
        }.value

        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverPosterImage = poster
        screensaverVideoPath = destination.path
        if let previousURL {
            try? fileManager.removeItem(at: previousURL)
            try? fileManager.removeItem(at: posterURL(for: previousURL))
        }
    }

    func removeScreensaverVideo() {
        let previousURL = screensaverVideoURL
        objectWillChange.send()
        screensaverPosterImage = nil
        screensaverVideoPath = ""
        if let previousURL {
            try? FileManager.default.removeItem(at: previousURL)
            try? FileManager.default.removeItem(at: posterURL(for: previousURL))
        }
    }
}
