import SwiftUI
import AppKit

struct AudioPlayerView: View {
    @EnvironmentObject var appState: AppState
    @State private var exportError: String?

    var body: some View {
        HStack(spacing: 16) {
            Button {
                appState.audioManager.togglePlayback()
            } label: {
                Image(systemName: appState.audioManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .disabled(appState.audioManager.currentAudioURL == nil)

            Button {
                appState.audioManager.stop()
            } label: {
                Image(systemName: "stop.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .disabled(appState.audioManager.currentAudioURL == nil)

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { appState.audioManager.currentTime },
                        set: { appState.audioManager.seek(to: $0) }
                    ),
                    in: 0...(max(appState.audioManager.duration, 0.01))
                )

                HStack {
                    Text(Self.formatTime(appState.audioManager.currentTime))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let exportError {
                        Text(exportError)
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                    Spacer()
                    Text(Self.formatTime(appState.audioManager.duration))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                exportAudio()
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .disabled(appState.audioManager.currentAudioURL == nil)
            .help("Export audio file")
        }
    }

    private static func formatTime(_ time: TimeInterval) -> String {
        let mins = Int(time) / 60
        let secs = Int(time) % 60
        let ms = Int((time - Double(Int(time))) * 10)
        return String(format: "%d:%02d.%d", mins, secs, ms)
    }

    private func exportAudio() {
        guard let sourceURL = appState.audioManager.currentAudioURL else { return }
        exportError = nil
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.wav]
        panel.nameFieldStringValue = sourceURL.lastPathComponent
        if panel.runModal() == .OK, let destURL = panel.url {
            do {
                try appState.audioManager.exportToFile(sourceURL: sourceURL, destinationURL: destURL)
            } catch {
                exportError = "Export failed: \(error.localizedDescription)"
            }
        }
    }
}
