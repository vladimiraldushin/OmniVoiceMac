import SwiftUI

struct AutoVoiceView: View {
    @EnvironmentObject var appState: AppState
    @State private var text = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var generationTask: Task<Void, Never>?

    private let maxTextLength = 10_000

    var body: some View {
        VStack(spacing: 20) {
            header

            VStack(alignment: .trailing, spacing: 4) {
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: 150)
                    .border(Color.secondary.opacity(0.3))
                Text("\(text.count)/\(maxTextLength)")
                    .font(.caption2)
                    .foregroundStyle(text.count > maxTextLength ? .red : .secondary)
            }
            .padding(.horizontal)

            NonVerbalToolbar(text: $text)

            HStack(spacing: 12) {
                generateButton
                if isGenerating {
                    Button("Cancel") {
                        cancelGeneration()
                    }
                    .buttonStyle(.bordered)
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.caption)
                    .padding(.horizontal)
            }

            Spacer()
        }
        .padding(.vertical)
        .onDisappear {
            generationTask?.cancel()
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Image(systemName: "wand.and.stars")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("Auto Voice")
                .font(.title2.bold())
            Text("The model automatically selects a voice")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var generateButton: some View {
        Button {
            generate()
        } label: {
            HStack {
                if isGenerating {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(isGenerating ? "Generating..." : "Generate Speech")
            }
            .frame(minWidth: 200)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || text.count > maxTextLength
                  || isGenerating
                  || appState.backendStatus != .ready)
        .keyboardShortcut(.return, modifiers: .command)
    }

    private func generate() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isGenerating = true
        errorMessage = nil
        appState.backendStatus = .generating

        generationTask = Task {
            do {
                try Task.checkCancellation()
                let request = GenerateAutoRequest(text: trimmed, params: appState.genParams)
                let start = Date()
                let audioData = try await appState.backendService.generateAuto(request: request)
                try Task.checkCancellation()
                let duration = Date().timeIntervalSince(start)
                let url = try appState.audioManager.loadAndPlay(data: audioData)

                appState.addToHistory(GenerationRecord(
                    date: Date(), mode: .auto, text: trimmed,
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
