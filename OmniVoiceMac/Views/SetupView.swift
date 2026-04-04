import SwiftUI

struct SetupView: View {
    @EnvironmentObject var appState: AppState
    @State private var isInstalling = false
    @State private var logOutput = ""
    @State private var installComplete = false
    @State private var installError = false
    @State private var pythonAvailable: Bool?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "waveform.badge.mic")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            Text("OmniVoice Setup")
                .font(.largeTitle.bold())

            Text("This app requires a Python environment with OmniVoice installed.\nThe setup will create a virtual environment and install all dependencies.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 500)

            if isInstalling {
                installingView
            } else if installComplete {
                completeView
            } else if installError {
                errorView
            } else {
                preInstallView
            }

            Spacer()
        }
        .padding(40)
        .frame(minWidth: 700, minHeight: 500)
        .task {
            // Check Python async to avoid blocking main thread
            pythonAvailable = await checkPythonAsync()
        }
    }

    private var preInstallView: some View {
        VStack(spacing: 16) {
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    requirement("Python 3.10+", check: pythonAvailable)
                    requirement("pip", check: pythonAvailable)
                    Label("~2 GB disk space for model", systemImage: "internaldrive")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
            }

            Button("Install OmniVoice") {
                startSetup()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(pythonAvailable == false)
        }
    }

    private var installingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            logScrollView
        }
    }

    private var completeView: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(.green)
            Text("Setup complete!")
                .font(.headline)
            Button("Launch OmniVoice") {
                appState.needsSetup = false
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var errorView: some View {
        VStack(spacing: 12) {
            Image(systemName: "xmark.circle.fill")
                .font(.title)
                .foregroundStyle(.red)
            Text("Setup failed. Check logs above.")
                .font(.headline)
            logScrollView
            Button("Retry") {
                installError = false
                startSetup()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var logScrollView: some View {
        ScrollView {
            Text(logOutput)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxWidth: 600, maxHeight: 200)
        .background(Color(nsColor: .textBackgroundColor))
        .cornerRadius(8)
    }

    @ViewBuilder
    private func requirement(_ label: String, check: Bool?) -> some View {
        HStack {
            if let check {
                Image(systemName: check ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(check ? .green : .red)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(label)
                .font(.callout)
        }
    }

    private func checkPythonAsync() async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                // Check multiple Python locations including Homebrew
                let candidates = [
                    "/opt/homebrew/bin/python3.13",
                    "/opt/homebrew/bin/python3.12",
                    "/opt/homebrew/bin/python3.11",
                    "/opt/homebrew/bin/python3.10",
                    "/usr/local/bin/python3",
                    "/usr/bin/python3",
                ]
                for path in candidates {
                    guard FileManager.default.isExecutableFile(atPath: path) else { continue }
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: path)
                    process.arguments = ["-c", "import sys; assert sys.version_info >= (3, 10)"]
                    let pipe = Pipe()
                    process.standardOutput = pipe
                    process.standardError = pipe
                    do {
                        try process.run()
                        process.waitUntilExit()
                        if process.terminationStatus == 0 {
                            continuation.resume(returning: true)
                            return
                        }
                    } catch {
                        continue
                    }
                }
                continuation.resume(returning: false)
            }
        }
    }

    private func startSetup() {
        isInstalling = true
        logOutput = ""

        appState.processManager.runSetup(
            progressHandler: { line in
                logOutput += line
            },
            completion: { success in
                isInstalling = false
                if success {
                    installComplete = true
                } else {
                    installError = true
                }
            }
        )
    }
}
