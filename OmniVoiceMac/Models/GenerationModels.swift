import Foundation

struct GenerationParams: Codable {
    var numStep: Int = 16  // 16 for faster CPU generation, 32 for higher quality
    var guidanceScale: Double = 2.0
    var speed: Double? = nil
    var tShift: Double = 0.1
    var positionTemperature: Double = 5.0
    var classTemperature: Double = 0.0

    enum CodingKeys: String, CodingKey {
        case numStep = "num_step"
        case guidanceScale = "guidance_scale"
        case speed
        case tShift = "t_shift"
        case positionTemperature = "position_temperature"
        case classTemperature = "class_temperature"
    }
}

struct GenerateDesignRequest: Codable {
    var text: String
    var instruct: String
    var numStep: Int
    var guidanceScale: Double
    var speed: Double?
    var tShift: Double
    var positionTemperature: Double
    var classTemperature: Double

    enum CodingKeys: String, CodingKey {
        case text, instruct, speed
        case numStep = "num_step"
        case guidanceScale = "guidance_scale"
        case tShift = "t_shift"
        case positionTemperature = "position_temperature"
        case classTemperature = "class_temperature"
    }

    init(text: String, instruct: String, params: GenerationParams) {
        self.text = text
        self.instruct = instruct
        self.numStep = params.numStep
        self.guidanceScale = params.guidanceScale
        self.speed = params.speed
        self.tShift = params.tShift
        self.positionTemperature = params.positionTemperature
        self.classTemperature = params.classTemperature
    }
}

struct GenerateAutoRequest: Codable {
    var text: String
    var numStep: Int
    var guidanceScale: Double
    var speed: Double?
    var tShift: Double
    var positionTemperature: Double
    var classTemperature: Double

    enum CodingKeys: String, CodingKey {
        case text, speed
        case numStep = "num_step"
        case guidanceScale = "guidance_scale"
        case tShift = "t_shift"
        case positionTemperature = "position_temperature"
        case classTemperature = "class_temperature"
    }

    init(text: String, params: GenerationParams) {
        self.text = text
        self.numStep = params.numStep
        self.guidanceScale = params.guidanceScale
        self.speed = params.speed
        self.tShift = params.tShift
        self.positionTemperature = params.positionTemperature
        self.classTemperature = params.classTemperature
    }
}

struct HealthResponse: Codable {
    let status: String
    let modelLoaded: Bool
    let modelLoading: Bool
    let modelError: String?
    let device: String

    enum CodingKeys: String, CodingKey {
        case status, device
        case modelLoaded = "model_loaded"
        case modelLoading = "model_loading"
        case modelError = "model_error"
    }
}

struct GenerationRecord: Identifiable {
    let id = UUID()
    let date: Date
    let mode: GenerationMode
    let text: String
    let audioURL: URL
    let duration: TimeInterval

    private static let dateFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateStyle = .short
        fmt.timeStyle = .medium
        return fmt
    }()

    var displayDate: String {
        Self.dateFormatter.string(from: date)
    }
}

enum GenerationMode: String, CaseIterable, Codable {
    case clone = "Voice Cloning"
    case design = "Voice Design"
    case auto = "Auto Voice"

    var icon: String {
        switch self {
        case .clone: return "waveform.and.mic"
        case .design: return "paintbrush"
        case .auto: return "wand.and.stars"
        }
    }
}

struct VoiceProfile: Identifiable, Codable {
    var id = UUID()
    var name: String
    var gender: String
    var age: String
    var pitch: String
    var accent: String
    var style: String?

    var instruct: String {
        var parts = [gender, age, pitch]
        if !accent.isEmpty { parts.append("\(accent) accent") }
        if let style, !style.isEmpty { parts.append(style) }
        return parts.joined(separator: ", ")
    }
}
