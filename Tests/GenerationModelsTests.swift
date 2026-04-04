import XCTest
@testable import OmniVoiceMac

final class GenerationModelsTests: XCTestCase {

    // MARK: - GenerationParams

    func testGenerationParamsDefaults() {
        let params = GenerationParams()
        XCTAssertEqual(params.numStep, 32)
        XCTAssertEqual(params.guidanceScale, 2.0)
        XCTAssertNil(params.speed)
        XCTAssertEqual(params.tShift, 0.1)
        XCTAssertEqual(params.positionTemperature, 5.0)
        XCTAssertEqual(params.classTemperature, 0.0)
    }

    func testGenerationParamsEncoding() throws {
        let params = GenerationParams()
        let data = try JSONEncoder().encode(params)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["num_step"] as? Int, 32)
        XCTAssertEqual(json["guidance_scale"] as? Double, 2.0)
        XCTAssertEqual(json["t_shift"] as? Double, 0.1)
        XCTAssertEqual(json["position_temperature"] as? Double, 5.0)
        XCTAssertEqual(json["class_temperature"] as? Double, 0.0)
        // speed should be nil/missing when not set
        XCTAssertTrue(json["speed"] is NSNull || json["speed"] == nil)
    }

    func testGenerationParamsEncodingWithSpeed() throws {
        var params = GenerationParams()
        params.speed = 1.5
        let data = try JSONEncoder().encode(params)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["speed"] as? Double, 1.5)
    }

    func testGenerationParamsRoundTrip() throws {
        var params = GenerationParams()
        params.numStep = 16
        params.guidanceScale = 3.0
        params.speed = 1.2
        params.tShift = 0.3

        let data = try JSONEncoder().encode(params)
        let decoded = try JSONDecoder().decode(GenerationParams.self, from: data)

        XCTAssertEqual(decoded.numStep, 16)
        XCTAssertEqual(decoded.guidanceScale, 3.0)
        XCTAssertEqual(decoded.speed, 1.2)
        XCTAssertEqual(decoded.tShift, 0.3)
    }

    // MARK: - GenerateAutoRequest

    func testGenerateAutoRequestEncoding() throws {
        let params = GenerationParams()
        let request = GenerateAutoRequest(text: "Hello world", params: params)
        let data = try JSONEncoder().encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["text"] as? String, "Hello world")
        XCTAssertEqual(json["num_step"] as? Int, 32)
        XCTAssertEqual(json["guidance_scale"] as? Double, 2.0)
    }

    // MARK: - GenerateDesignRequest

    func testGenerateDesignRequestEncoding() throws {
        let params = GenerationParams()
        let request = GenerateDesignRequest(
            text: "Hello", instruct: "female, young adult", params: params
        )
        let data = try JSONEncoder().encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["text"] as? String, "Hello")
        XCTAssertEqual(json["instruct"] as? String, "female, young adult")
    }

    // MARK: - HealthResponse

    func testHealthResponseDecoding() throws {
        let json = """
        {
            "status": "ok",
            "model_loaded": true,
            "model_loading": false,
            "model_error": null,
            "device": "mps"
        }
        """.data(using: .utf8)!

        let health = try JSONDecoder().decode(HealthResponse.self, from: json)
        XCTAssertEqual(health.status, "ok")
        XCTAssertTrue(health.modelLoaded)
        XCTAssertFalse(health.modelLoading)
        XCTAssertNil(health.modelError)
        XCTAssertEqual(health.device, "mps")
    }

    func testHealthResponseWithError() throws {
        let json = """
        {
            "status": "ok",
            "model_loaded": false,
            "model_loading": false,
            "model_error": "CUDA out of memory",
            "device": "cuda:0"
        }
        """.data(using: .utf8)!

        let health = try JSONDecoder().decode(HealthResponse.self, from: json)
        XCTAssertFalse(health.modelLoaded)
        XCTAssertEqual(health.modelError, "CUDA out of memory")
    }

    // MARK: - GenerationMode

    func testGenerationModeAllCases() {
        XCTAssertEqual(GenerationMode.allCases.count, 3)
        XCTAssertTrue(GenerationMode.allCases.contains(.clone))
        XCTAssertTrue(GenerationMode.allCases.contains(.design))
        XCTAssertTrue(GenerationMode.allCases.contains(.auto))
    }

    func testGenerationModeIcons() {
        XCTAssertFalse(GenerationMode.clone.icon.isEmpty)
        XCTAssertFalse(GenerationMode.design.icon.isEmpty)
        XCTAssertFalse(GenerationMode.auto.icon.isEmpty)
    }

    func testGenerationModeCodable() throws {
        let mode = GenerationMode.design
        let data = try JSONEncoder().encode(mode)
        let decoded = try JSONDecoder().decode(GenerationMode.self, from: data)
        XCTAssertEqual(decoded, mode)
    }

    // MARK: - VoiceProfile

    func testVoiceProfileInstruct() {
        let profile = VoiceProfile(
            name: "Test", gender: "female", age: "young adult",
            pitch: "high", accent: "british", style: nil
        )
        XCTAssertEqual(profile.instruct, "female, young adult, high, british accent")
    }

    func testVoiceProfileInstructWithStyle() {
        let profile = VoiceProfile(
            name: "Test", gender: "male", age: "elderly",
            pitch: "low", accent: "", style: "whisper"
        )
        XCTAssertEqual(profile.instruct, "male, elderly, low, whisper")
    }

    func testVoiceProfileInstructNoAccentNoStyle() {
        let profile = VoiceProfile(
            name: "Test", gender: "female", age: "child",
            pitch: "very high", accent: "", style: nil
        )
        XCTAssertEqual(profile.instruct, "female, child, very high")
    }

    func testVoiceProfileCodableRoundTrip() throws {
        let profile = VoiceProfile(
            name: "My Voice", gender: "female", age: "young adult",
            pitch: "moderate", accent: "british", style: "whisper"
        )
        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(VoiceProfile.self, from: data)

        XCTAssertEqual(decoded.name, "My Voice")
        XCTAssertEqual(decoded.gender, "female")
        XCTAssertEqual(decoded.accent, "british")
        XCTAssertEqual(decoded.style, "whisper")
        XCTAssertEqual(decoded.id, profile.id)
    }

    // MARK: - GenerationRecord

    func testGenerationRecordDisplayDate() {
        let record = GenerationRecord(
            date: Date(), mode: .auto, text: "Test",
            audioURL: URL(fileURLWithPath: "/tmp/test.wav"), duration: 1.5
        )
        XCTAssertFalse(record.displayDate.isEmpty)
    }

    func testGenerationRecordUniqueIds() {
        let r1 = GenerationRecord(
            date: Date(), mode: .auto, text: "A",
            audioURL: URL(fileURLWithPath: "/tmp/a.wav"), duration: 1.0
        )
        let r2 = GenerationRecord(
            date: Date(), mode: .auto, text: "B",
            audioURL: URL(fileURLWithPath: "/tmp/b.wav"), duration: 1.0
        )
        XCTAssertNotEqual(r1.id, r2.id)
    }
}
