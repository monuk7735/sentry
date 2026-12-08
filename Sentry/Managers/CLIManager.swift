//
//  CLIManager.swift
//  Sentry
//
//  Created by Monu Kumar on 28/05/26.
//

import Foundation
import Combine

struct CLISession: Identifiable, Equatable {
    let id: String
    var title: String
    var lines: [String]
    var status: String // "running", "success", "failed", "completed", ""
    var clearOnExit: Bool
    var lastUpdated: Date
}

class CLIManager: ObservableObject {

    static let shared = CLIManager()

    @Published var sessions: [CLISession] = []
    @Published var selectedSessionId: String?

    var activeSession: CLISession? {
        if let selectedSessionId,
           let match = sessions.first(where: { $0.id == selectedSessionId }) {
            return match
        }
        return sessions.last
    }

    var title: String { activeSession?.title ?? "" }
    var lines: [String] { activeSession?.lines ?? [] }
    var status: String { activeSession?.status ?? "" }
    var isVisible: Bool { !sessions.isEmpty }

    private var autoHideTimers: [String: Timer] = [:]
    private let notificationName = Notification.Name("com.monuk7735.sentry.cli.update")

    private init() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleCliUpdate(_:)),
            name: notificationName,
            object: nil
        )
    }

    @objc private func handleCliUpdate(_ notification: Notification) {
        guard let userInfo = notification.userInfo else { return }

        let newTitle = userInfo["title"] as? String ?? "Command Progress"
        let sessionId = (userInfo["sessionId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? newTitle
        let newLines = userInfo["lines"] as? [String] ?? []
        let newStatus = userInfo["status"] as? String ?? ""
        let clearOnExit = userInfo["clearOnExit"] as? Bool ?? false

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.autoHideTimers[sessionId]?.invalidate()
            self.autoHideTimers.removeValue(forKey: sessionId)

            if newLines.isEmpty {
                self.removeSession(id: sessionId)
                return
            }

            let updated = CLISession(
                id: sessionId,
                title: newTitle,
                lines: newLines,
                status: newStatus,
                clearOnExit: clearOnExit,
                lastUpdated: Date()
            )

            if let index = self.sessions.firstIndex(where: { $0.id == sessionId }) {
                self.sessions[index] = updated
                if self.selectedSessionId == nil {
                    self.selectedSessionId = sessionId
                }
            } else {
                self.sessions.append(updated)
                self.selectedSessionId = sessionId
            }

            if newStatus == "success" || newStatus == "failed" || newStatus == "completed" {
                let delay: TimeInterval = clearOnExit ? 3.0 : 300.0
                self.autoHideTimers[sessionId] = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                    self?.removeSession(id: sessionId)
                }
            }
        }
    }

    func selectSession(_ id: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sessions.contains(where: { $0.id == id }) else { return }
            self.selectedSessionId = id
        }
    }

    func removeSession(id: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.autoHideTimers[id]?.invalidate()
            self.autoHideTimers.removeValue(forKey: id)
            self.sessions.removeAll { $0.id == id }
            if self.selectedSessionId == id {
                self.selectedSessionId = self.sessions.last?.id
            }
        }
    }

    func hide() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.autoHideTimers.values.forEach { $0.invalidate() }
            self.autoHideTimers.removeAll()
            self.sessions.removeAll()
            self.selectedSessionId = nil
        }
    }
}
