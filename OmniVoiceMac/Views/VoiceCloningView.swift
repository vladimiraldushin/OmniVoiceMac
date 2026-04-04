import SwiftUI
import UniformTypeIdentifiers

struct VoiceCloningView: View {
    @EnvironmentObject var appState: AppState
    @State private var text = ""
    @State private var refAudioURL: URL?
    @State private var refText = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var isDragOver = false
    @State private var generationTask: Task<Void, Never>?

    private let maxTextLength = 10_000
    private let maxFileSize = 50 * 1024 * 1024 // 50 MB

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                refAudioSection

                GroupBox("Reference Transcription (Optional)") {
                    TextField("Leave empty for automatic transcription via Whisper", text: $refText)
                        .textFieldStyle(.plain)
                        .padding(8)
                }
                .padding(.horizontal)

                GroupBox("Text to Generate") {
                    VStack(alignment: .trailing, spacing: 4) {
                        TextEditor(text: $text)
                            .font(.body)
                            .frame(minHeight: 120)
                        Text("\(text.count)/\(maxTextLength)")
                            .font(.caption2)
                            .foregroundStyle(text.count > maxTextLength ? .red : .secondary)
                    }
                }
                .padding(.horizontal)

                NonVerbalToolbar(text: $text)

                HStack(spacing: 12) {
                    generateButton
                    if isGenerating {
                        Button("Cancel") { cancelGeneration() }
                            .buttonStyle(.bordered)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.caption)
                        .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
        .onDisappear { generationTask?.cancel() }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Image(systemName: "waveform.and.mic")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("Voice Cloning")
                .font(.title2.bold())
            Text("Clone a voice from a short audio sample")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var refAudioSection: some View {
        GroupBox("Reference Audio") {
            VStack(spacing: 12) {
                if let url = refAudioURL {
                    HStack {
                        Image(systemName: "waveform")
                            .foregroundStyle(.green)
                        Text(url.lastPathComponent)
                            .lineLimit(1)
                        Spacer()
                        Button("Remove") {
                            refAudioURL = nil
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.red)
                    }
                    .padding(8)
                } else {
                    dropZone
                }
            }
        }
        .padding(.horizontal)
    }

    private var dropZone: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.down.doc")
                .font(.title)
                .foregroundStyle(.secondary)
            Text("Drop audio file here")
                .foregroundStyle(.secondary)
            Text("or")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("Choose File...") {
                chooseFile()
            }
            Text("Max \(maxFileSize / 1024 / 1024) MB")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 120)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8]))
                .foregroundStyle(isDragOver ? Color.accentColor : .secondary.opacity(0.3))
        )
        .background(isDragOver ? Color.accentColor.opacity(0.05) : .clear)
        .cornerRadius(8)
        .onDrop(of: [.audio, .fileURL], isTargeted: $isDragOver) { providers in
            handleDrop(providers)
        }
    }

    private var generateButton: some View {
        Button {
            generate()
        } label: {
            HStack {
                if isGenerating {
                    ProgressView().controlSize(.small)
                }
                Text(isGenerating ? "Generating..." : "Generate Speech")
            }
            .frame(minWidth: 200)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || text.count > maxTextLength
                  || refAudioURL == nil
                  || isGenerating
                  || appState.backendStatus != .ready)
        .keyboardShortcut(.return, modifiers: .command)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .wav, .mp3, .aiff]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            validateAndSetAudio(url)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                    if let data = item as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        DispatchQueue.main.async {
                            validateAndSetAudio(url)
                        }
                    }
                }
                return true
            }
        }
        return false
    }

    private func validateAndSetAudio(_ url: URL) {
        // Check file size
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int, size <= maxFileSize else {
            errorMessage = "File too large. Maximum size is \(maxFileSize / 1024 / 1024) MB."
            return
        }
        errorMessage = nil
        refAudioURL = url
    }

    private func generate() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let audioURL = refAudioURL else { return }
        isGenerating = true
        errorMessage = nil
        appState.backendStatus = .generating

        generationTask = Task {
            do {
                try Task.checkCancellation()
                let start = Date()
                let audioData = try await appState.backendService.generateClone(
                    text: trimmed,
                    refAudioURL: audioURL,
                    refText: refText.isEmpty ? nil : refText,
                    params: appState.genParams
                )
                try Task.checkCancellation()
                let duration = Date().timeIntervalSince(start)
                let url = try appState.audioManager.loadAndPlay(data: audioData)

                appState.addToHistory(GenerationRecord(
                    date: Date(), mode: .clone, text: trimmed,
                    audioURL: url, duration: duration
                ))
            } catch is CancellationError {
                // User cancelled
            } catch {
                errorMessage = error.localizedDescription
            }
            appState.backendStatus = .ready
            isGenerating = false
            generationTask = nil
        }
    }

    private func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
        appState.backendStatus = .ready
    }
}
