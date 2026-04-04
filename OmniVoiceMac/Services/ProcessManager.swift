import Foundation
import os.log

private let logger = Logger(subsystem: "com.aldushin.OmniVoiceMac", category: "ProcessManager")

@MainActor
final class ProcessManager: ObservableObject {
    private var serverProcess: Process?
    private let port: Int = 8765
    private(set) var authToken: String = ""

    var serverURL: URL {
        URL(string: "http://127.0.0.1:\(port)")!
    }

    var isRunning: Bool {
        serverProcess?.isRunning ?? false
    }

    func startServer(completion: @escaping @MainActor (Bool) -> Void) {
        guard !isRunning else {
            completion(true)
            return
        }

        let venvPython = AppState.venvPath.appendingPathComponent("bin/python3").path
        let backend = backendPath()
        let serverScript = backend.appendingPathComponent("server.py").path

        logger.info("Bundle URL: \(Bundle.main.bundleURL.path)")
        logger.info("Resource URL: \(Bundle.main.resourceURL?.path ?? "nil")")
        logger.info("Backend path: \(backend.path)")
        logger.info("Server script: \(serverScript) exists=\(FileManager.default.fileExists(atPath: serverScript))")
        logger.info("Venv python: \(venvPython) exists=\(FileManager.default.fileExists(atPath: venvPython))")

        guard FileManager.default.fileExists(atPath: venvPython) else {
            logger.error("venv python not found!")
            completion(false)
            return
        }

        guard FileManager.default.fileExists(atPath: serverScript) else {
            logger.error("server.py not found at \(serverScript)!")
            completion(false)
            return
        }

        // Generate auth token for this session
        authToken = UUID().uuidString

        let process = Process()
        process.executableURL = URL(fileURLWithPath: venvPython)
        process.arguments = [serverScript]
        var env = ProcessInfo.processInfo.environment
        env["OMNIVOICE_PORT"] = "\(port)"
        env["OMNIVOICE_TOKEN"] = authToken
        process.environment = env

        // Set process group so children are killed with parent
        process.qualityOfService = .userInitiated

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                print("[OmniVoice Server] \(str)", terminator: "")
            }
        }

        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.serverProcess = nil
                // Clean up pipe handler
                pipe.fileHandleForReading.readabilityHandler = nil
            }
        }

        do {
            try process.run()
            serverProcess = process

            // Poll /health until server responds
            pollHealth(attempts: 60, completion: completion)
        } catch {
            print("Failed to start server: \(error)")
            completion(false)
        }
    }

    func stopServer() {
        guard let process = serverProcess, process.isRunning else {
            serverProcess = nil
            return
        }
        process.terminate()
        // Wait briefly for graceful shutdown
        DispatchQueue.global().async {
            process.waitUntilExit()
        }
        serverProcess = nil
    }

    func runSetup(
        progressHandler: @escaping @Sendable (String) -> Void,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        let setupScript = backendPath().appendingPathComponent("setup.sh").path
        let venvDir = AppState.venvPath.path

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [setupScript, venvDir]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                DispatchQueue.main.async {
                    progressHandler(str)
                }
            }
        }

        process.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                completion(proc.terminationStatus == 0)
            }
        }

        do {
            try process.run()
        } catch {
            completion(false)
        }
    }

    private func pollHealth(attempts: Int, completion: @escaping @MainActor (Bool) -> Void) {
        guard attempts > 0 else {
            completion(false)
            return
        }

        let url = serverURL.appendingPathComponent("health")
        let task = URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                DispatchQueue.main.async { completion(true) }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self?.pollHealth(attempts: attempts - 1, completion: completion)
                }
            }
        }
        task.resume()
    }

    private func backendPath() -> URL {
        // 1. App bundle Resources/backend (Xcode build)
        if let resourceURL = Bundle.main.resourceURL {
            let bundlePath = resourceURL.appendingPathComponent("backend")
            if FileManager.default.fileExists(atPath: bundlePath.appendingPathComponent("server.py").path) {
                return bundlePath
            }
        }
        // 2. Inside Contents/ of the app bundle
        let contentsBackend = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Resources/backend")
        if FileManager.default.fileExists(atPath: contentsBackend.appendingPathComponent("server.py").path) {
            return contentsBackend
        }
        // 3. Sibling to the .app bundle (development with Xcode)
        let siblingPath = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .appendingPathComponent("backend")
        if FileManager.default.fileExists(atPath: siblingPath.appendingPathComponent("server.py").path) {
            return siblingPath
        }
        // 4. Source directory (SPM / development fallback)
        // Walk up from the executable to find the project root
        var dir = URL(fileURLWithPath: Bundle.main.executablePath ?? "")
        for _ in 0..<6 {
            dir = dir.deletingLastPathComponent()
            let candidate = dir.appendingPathComponent("backend")
            if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("server.py").path) {
                return candidate
            }
        }
        // 5. Current working directory
        let cwdPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("backend")
        return cwdPath
    }
}
