import Foundation
import AVFoundation
import Combine

@MainActor
final class AudioManager: ObservableObject {
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var currentAudioURL: URL?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func loadAndPlay(data: Data) throws -> URL {
        let fileName = "omnivoice_\(Int(Date().timeIntervalSince1970)).wav"
        let url = AppState.audioOutputDir.appendingPathComponent(fileName)
        try data.write(to: url)
        try play(url: url)
        return url
    }

    func play(url: URL) throws {
        stop()
        player = try AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        duration = player?.duration ?? 0
        currentAudioURL = url
        player?.play()
        isPlaying = true
        startTimer()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTimer()
    }

    func resume() {
        player?.play()
        isPlaying = true
        startTimer()
    }

    func stop() {
        stopTimer()
        player?.stop()
        player = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    func seek(to time: TimeInterval) {
        player?.currentTime = time
        currentTime = time
    }

    func togglePlayback() {
        if isPlaying {
            pause()
        } else if player != nil {
            resume()
        }
    }

    func exportToFile(sourceURL: URL, destinationURL: URL) throws {
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
    }

    private func startTimer() {
        stopTimer()
        // Timer on main run loop is guaranteed since class is @MainActor
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let player = self.player else { return }
                self.currentTime = player.currentTime
                if !player.isPlaying {
                    self.isPlaying = false
                    self.stopTimer()
                }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
