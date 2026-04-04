import SwiftUI

struct VoiceDesignView: View {
    @EnvironmentObject var appState: AppState
    @State private var text = ""
    @State private var gender = "female"
    @State private var age = "young adult"
    @State private var pitch = "moderate"
    @State private var accent = ""
    @State private var style = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var savedProfiles: [VoiceProfile] = []
    @State private var showSaveProfile = false
    @State private var newProfileName = ""
    @State private var generationTask: Task<Void, Never>?

    private let maxTextLength = 10_000
    private let genders = ["male", "female"]
    private let ages = ["child", "teenager", "young adult", "middle-aged", "elderly"]
    private let pitches = ["very low", "low", "moderate", "high", "very high"]
    private let accents = ["", "american", "british", "australian", "canadian", "indian",
                           "chinese", "korean", "japanese", "portuguese", "russian"]
    private let styles = ["", "whisper"]

    private var instruct: String {
        var parts = [gender, age, "\(pitch) pitch"]
        if !accent.isEmpty { parts.append("\(accent) accent") }
        if !style.isEmpty { parts.append(style) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header

                GroupBox("Voice Attributes") {
                    VStack(spacing: 12) {
                        attributePicker("Gender", selection: $gender, options: genders)
                        attributePicker("Age", selection: $age, options: ages)
                        attributePicker("Pitch", selection: $pitch, options: pitches)
                        attributePicker("Accent", selection: $accent, options: accents)
                        attributePicker("Style", selection: $style, options: styles)
                    }
                    .padding(.vertical, 8)
                }
                .padding(.horizontal)

                GroupBox("Voice Description") {
                    Text(instruct)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .padding(.horizontal)

                HStack {
                    if !savedProfiles.isEmpty {
                        Menu("Load Profile") {
                            ForEach(savedProfiles) { profile in
                                Button(profile.name) { loadProfile(profile) }
                            }
                        }
                    }
                    Button("Save Profile") { showSaveProfile = true }
                }

                VStack(alignment: .trailing, spacing: 4) {
                    TextEditor(text: $text)
                        .font(.body)
                        .frame(minHeight: 120)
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
                        Button("Cancel") { cancelGeneration() }
                            .buttonStyle(.bordered)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }
            .padding(.vertical)
        }
        .alert("Save Voice Profile", isPresented: $showSaveProfile) {
            TextField("Profile Name", text: $newProfileName)
            Button("Save") { saveCurrentProfile() }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear { loadProfiles() }
        .onDisappear { generationTask?.cancel() }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Image(systemName: "paintbrush")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("Voice Design")
                .font(.title2.bold())
            Text("Describe your desired voice with attributes")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func attributePicker(_ label: String, selection: Binding<String>, options: [String]) -> some View {
        HStack {
            Text(label)
                .frame(width: 80, alignment: .trailing)
            Picker("", selection: selection) {
                ForEach(options, id: \.self) { option in
                    Text(option.isEmpty ? "None" : option.capitalized).tag(option)
                }
            }
            .pickerStyle(.segmented)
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
                let request = GenerateDesignRequest(text: trimmed, instruct: instruct, params: appState.genParams)
                let start = Date()
                let audioData = try await appState.backendService.generateDesign(request: request)
                try Task.checkCancellation()
                let duration = Date().timeIntervalSince(start)
                let url = try appState.audioManager.loadAndPlay(data: audioData)

                appState.addToHistory(GenerationRecord(
                    date: Date(), mode: .design, text: trimmed,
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

    private func loadProfile(_ profile: VoiceProfile) {
        gender = profile.gender
        age = profile.age
        pitch = profile.pitch
        accent = profile.accent
        style = profile.style ?? ""
    }

    private func saveCurrentProfile() {
        let profile = VoiceProfile(
            name: newProfileName, gender: gender, age: age,
            pitch: pitch, accent: accent, style: style.isEmpty ? nil : style
        )
        savedProfiles.append(profile)
        saveProfiles()
        newProfileName = ""
    }

    private var profilesURL: URL {
        AppState.appSupportDir.appendingPathComponent("voice_profiles.json")
    }

    private func loadProfiles() {
        guard let data = try? Data(contentsOf: profilesURL) else { return }
        savedProfiles = (try? JSONDecoder().decode([VoiceProfile].self, from: data)) ?? []
    }

    private func saveProfiles() {
        guard let data = try? JSONEncoder().encode(savedProfiles) else { return }
        try? data.write(to: profilesURL)
    }
}
