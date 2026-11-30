//
//  ScreensaverVideoHelper.swift
//  Sentry
//
//  Created by Monu Kumar on 30/11/26.
//

import AppKit
import AVFoundation
import ImageIO

enum ScreensaverVideoHelper {

    static var screenAspectRatio: CGFloat {
        guard let frame = (NSScreen.main ?? NSScreen.screens.first)?.frame, frame.height > 0 else {
            return 16.0 / 9.0
        }
        return frame.width / frame.height
    }

    nonisolated static func posterURL(for videoURL: URL) -> URL {
        videoURL.deletingPathExtension().appendingPathExtension("poster.jpg")
    }

    nonisolated static func loadCachedPoster(for videoURL: URL) -> CGImage? {
        let thumbURL = posterURL(for: videoURL)
        guard let source = CGImageSourceCreateWithURL(thumbURL as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    nonisolated static func extractPosterFrame(from videoURL: URL) -> CGImage? {
        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1920, height: 1080)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .positiveInfinity
        guard let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil) else {
            return nil
        }

        let thumbURL = posterURL(for: videoURL)
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        if let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
            try? jpegData.write(to: thumbURL, options: .atomic)
        }
        return cgImage
    }

    static func importVideo(from source: URL) async throws -> (videoURL: URL, poster: CGImage?) {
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

        let poster = try await Task.detached(priority: .userInitiated) {
            try FileManager.default.copyItem(at: source, to: destination)
            return Self.extractPosterFrame(from: destination)
        }.value

        return (destination, poster)
    }

    static func removeFiles(for videoURL: URL) {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: videoURL)
        try? fileManager.removeItem(at: posterURL(for: videoURL))
    }

    static func pruneOrphanedFiles(keeping activeVideoURL: URL) {
        let fileManager = FileManager.default
        let directory = activeVideoURL.deletingLastPathComponent()
        let keepNames: Set<String> = [
            activeVideoURL.lastPathComponent,
            posterURL(for: activeVideoURL).lastPathComponent
        ]
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return }

        for item in contents where !keepNames.contains(item.lastPathComponent) {
            try? fileManager.removeItem(at: item)
        }
    }
}
