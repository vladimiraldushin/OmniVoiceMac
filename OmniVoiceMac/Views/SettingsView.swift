import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text("Generation Settings")
                .font(.title2.bold())
                .padding()

            Form {
                Section("Diffusion Parameters") {
                    HStack {
                        Text("Steps")
                        Spacer()
                        Slider(value: Binding(
                            get: { Double(appState.genParams.numStep) },
                            set: { appState.genParams.numStep = Int($0) }
                        ), in: 4...64, step: 4)
                        Text("\(appState.genParams.numStep)")
                            .monospacedDigit()
                            .frame(width: 30)
                    }
                    .help("Number of diffusion steps. Lower = faster, higher = better quality. Default: 32")

                    HStack {
                        Text("Guidance Scale")
                        Spacer()
                        Slider(value: $appState.genParams.guidanceScale, in: 0.0...5.0, step: 0.1)
                        Text(String(format: "%.1f", appState.genParams.guidanceScale))
                            .monospacedDigit()
                            .frame(width: 30)
                    }
                    .help("Classifier-free guidance strength. Default: 2.0")

                    HStack {
                        Text("T-Shift")
                        Spacer()
                        Slider(value: $appState.genParams.tShift, in: 0.0...1.0, step: 0.05)
                        Text(String(format: "%.2f", appState.genParams.tShift))
                            .monospacedDigit()
                            .frame(width: 40)
                    }
                    .help("Noise schedule shift. Default: 0.1")
                }

                Section("Temperature") {
                    HStack {
                        Text("Position Temperature")
                        Spacer()
                        Slider(value: $appState.genParams.positionTemperature, in: 0.0...10.0, step: 0.5)
                        Text(String(format: "%.1f", appState.genParams.positionTemperature))
                            .monospacedDigit()
                            .frame(width: 30)
                    }
                    .help("Mask-position selection randomness. Default: 5.0")

                    HStack {
                        Text("Class Temperature")
                        Spacer()
                        Slider(value: $appState.genParams.classTemperature, in: 0.0...2.0, step: 0.1)
                        Text(String(format: "%.1f", appState.genParams.classTemperature))
                            .monospacedDigit()
                            .frame(width: 30)
                    }
                    .help("Token sampling randomness. Default: 0.0")
                }

                Section("Speed") {
                    Toggle("Custom Speed", isOn: Binding(
                        get: { appState.genParams.speed != nil },
                        set: { appState.genParams.speed = $0 ? 1.0 : nil }
                    ))

                    if let _ = appState.genParams.speed {
                        HStack {
                            Text("Speed Multiplier")
                            Spacer()
                            Slider(value: Binding(
                                get: { appState.genParams.speed ?? 1.0 },
                                set: { appState.genParams.speed = $0 }
                            ), in: 0.5...2.0, step: 0.1)
                            Text(String(format: "%.1f", appState.genParams.speed ?? 1.0))
                                .monospacedDigit()
                                .frame(width: 30)
                        }
                    }
                }

                Section {
                    Button("Reset to Defaults") {
                        appState.genParams = GenerationParams()
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 500, height: 550)
    }
}
