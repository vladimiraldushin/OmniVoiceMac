import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: GenerationMode = .auto
    @State private var showSettings = false

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(spacing: 0) {
                Group {
                    switch selectedTab {
                    case .auto:
                        AutoVoiceView()
                    case .design:
                        VoiceDesignView()
                    case .clone:
                        VoiceCloningView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                AudioPlayerView()
                    .frame(height: 80)
                    .padding(.horizontal)

                statusBar
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 300)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onAppear {
            appState.startBackend()
        }
    }

    private var sidebar: some View {
        List {
            Section("Generation Mode") {
                ForEach(GenerationMode.allCases, id: \.self) { mode in
                    Button {
                        selectedTab = mode
                    } label: {
                        Label(mode.rawValue, systemImage: mode.icon)
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                    .background(selectedTab == mode ? Color.accentColor.opacity(0.15) : .clear)
                    .cornerRadius(6)
                }
            }

            Section("History") {
                if appState.generationHistory.isEmpty {
                    Text("No generations yet")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                } else {
                    ForEach(appState.generationHistory) { record in
                        Button {
                            playHistoryRecord(record)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Image(systemName: record.mode.icon)
                                        .font(.caption)
                                    Text(record.mode.rawValue)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(record.text.prefix(60) + (record.text.count > 60 ? "..." : ""))
                                    .font(.caption2)
                                    .lineLimit(2)
                                Text(record.displayDate)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .toolbar {
            ToolbarItem {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gear")
                }
            }
        }
    }

    private var statusBar: some View {
        HStack {
            Circle()
                .fill(appState.backendStatus.color)
                .frame(width: 8, height: 8)
            Text(appState.backendStatus.displayText)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if appState.backendStatus == .error("Server crashed") {
                Button("Restart") {
                    appState.startBackend()
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func playHistoryRecord(_ record: GenerationRecord) {
        do {
            try appState.audioManager.play(url: record.audioURL)
        } catch {
            // File might have been deleted
            print("Failed to play history record: \(error)")
        }
    }
}
