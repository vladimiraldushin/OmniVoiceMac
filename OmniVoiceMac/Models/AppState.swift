import SwiftUI
import Combine
import os.log

private let appLogger = Logger(subsystem: "com.aldushin.OmniVoiceMac", category: "AppState")

@MainActor
final class AppState: ObservableObject {
    @Published var needsSetup: Bool = true
    @Published var backendStatus: BackendStatus = .stopped
    @Published var generationHistory: [GenerationRecord] = []
    @Published var genParams = GenerationParams()

    let processManager = ProcessManager()
    let backendService = BackendService()
    let audioManager = AudioManager()

    private var healthTimer: Timer?
    private var terminationObserver: Any?

    init() {
        checkSetup()
        setupTerminationHandler()
    }

    deinit {
        if let obs = terminationObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func checkSetup() {
        let venvPath = Self.venvPath
        let pythonPath = venvPath.appendingPathComponent("bin/python3")
        let exists = FileManager.default.fileExists(atPath: pythonPath.path)
        needsSetup = !exists
        appLogger.info("checkSetup: pythonPath=\(pythonPath.path) exists=\(exists) needsSetup=\(self.needsSetup)")
    }

    func startBackend() {
        backendStatus = .starting
        processManager.startServer { [weak self] success in
            guard let self else { return }
            if success {
                // Set auth token AFTER server started (token is generated in startServer)
                self.backendService.setAuthToken(self.processManager.authToken)
                self.backendStatus = .loadingModel
                self.startHealthPolling()
            } else {
                self.backendStatus = .error("Failed to start server")
            }
        }
    }

    func stopBackend() {
        stopHealthPolling()
        processManager.stopServer()
        backendStatus = .stopped
    }

    func addToHistory(_ record: GenerationRecord) {
        generationHistory.insert(record, at: 0)
        // Clean up audio files beyond limit
        while generationHistory.count > 50 {
            let removed = generationHistory.removeLast()
            try? FileManager.default.removeItem(at: removed.audioURL)
        }
        saveHistory()
    }

    func loadHistory() {
        let url = Self.appSupportDir.appendingPathComponent("history.json")
        guard let data = try? Data(contentsOf: url) else { return }
        let records = (try? JSONDecoder().decode([PersistedRecord].self, from: data)) ?? []
        generationHistory = records.compactMap { record in
            let audioURL = URL(fileURLWithPath: record.audioPath)
            guard FileManager.default.fileExists(atPath: audioURL.path) else { return nil }
            return GenerationRecord(
                date: record.date, mode: record.mode, text: record.text,
                audioURL: audioURL, duration: record.duration
            )
        }
    }

    // MARK: - Private

    private func saveHistory() {
        let records = generationHistory.map { record in
            PersistedRecord(
                date: record.date, mode: record.mode, text: record.text,
                audioPath: record.audioURL.path, duration: record.duration
            )
        }
        let url = Self.appSupportDir.appendingPathComponent("history.json")
        if let data = try? JSONEncoder().encode(records) {
            try? data.write(to: url)
        }
    }

    private func startHealthPolling() {
        healthTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.pollHealthOnce()
            }
        }
    }

    private func stopHealthPolling() {
        healthTimer?.invalidate()
        healthTimer = nil
    }

    private func pollHealthOnce() async {
        guard backendStatus == .loadingModel || backendStatus == .ready else { return }
        do {
            let health = try await backendService.checkHealth()
            if let error = health.modelError {
                backendStatus = .error("Model error: \(error)")
                stopHealthPolling()
            } else if health.modelLoaded {
                if backendStatus != .ready && backendStatus != .generating {
                    backendStatus = .ready
                    stopHealthPolling()
                }
            }
        } catch {
            // Server might have crashed
            if !processManager.isRunning {
                backendStatus = .error("Server crashed")
                stopHealthPolling()
            }
        }
    }

    private func setupTerminationHandler() {
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.processManager.stopServer()
        }
    }

    // MARK: - Paths

    static var appSupportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OmniVoiceMac")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var venvPath: URL {
        appSupportDir.appendingPathComponent("venv")
    }

    static var audioOutputDir: URL {
        let dir = appSupportDir.appendingPathComponent("output")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

enum BackendStatus: Equatable {
    case stopped
    case starting
    case loadingModel
    case ready
    case generating
    case error(String)

    var displayText: String {
        switch self {
        case .stopped: return "Stopped"
        case .starting: return "Starting server..."
        case .loadingModel: return "Loading model..."
        case .ready: return "Ready"
        case .generating: return "Generating..."
        case .error(let msg): return "Error: \(msg)"
        }
    }

    var color: Color {
        switch self {
        case .ready: return .green
        case .generating: return .orange
        case .error: return .red
        case .stopped: return .gray
        default: return .yellow
        }
    }
}

private struct PersistedRecord: Codable {
    let date: Date
    let mode: GenerationMode
    let text: String
    let audioPath: String
    let duration: TimeInterval
}
