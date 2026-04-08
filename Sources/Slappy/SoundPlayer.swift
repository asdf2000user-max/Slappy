import AVFoundation
import Foundation

/// Plays sound files using AVAudioPlayer on the main thread.
/// Audio data is loaded on a background queue and cached.
/// AVAudioPlayer requires the main RunLoop — never use from a plain DispatchQueue.

final class SoundPlayer: NSObject {
    var onLog: ((String) -> Void)?

    private var activePlayers: [AVAudioPlayer] = []
    private var cachedData:    [URL: Data]      = [:]
    private var packIndex:     [String: Int]    = [:]  // tracks next file index per pack
    private let loadQueue = DispatchQueue(label: "slappy.sound-player.load", qos: .userInitiated)

    func playNext(from pack: SoundPack, intensity: Float) {
        guard !pack.files.isEmpty else { return }
        let idx = packIndex[pack.id, default: 0] % pack.files.count
        let file = pack.files[idx]
        packIndex[pack.id] = idx + 1
        let volume = Float(0.3 + (0.7 * intensity))

        if let cached = cachedData[file] {
            play(data: cached, volume: volume, fileName: file.lastPathComponent, packName: pack.name)
            return
        }

        loadQueue.async { [weak self] in
            guard let self else { return }
            do {
                let data = try Data(contentsOf: file)
                DispatchQueue.main.async {
                    self.cachedData[file] = data
                    self.play(data: data, volume: volume, fileName: file.lastPathComponent, packName: pack.name)
                }
            } catch {
                DispatchQueue.main.async {
                    self.onLog?("Load failed: \(file.lastPathComponent) — \(error.localizedDescription)")
                }
            }
        }
    }

    /// Must be called on the main thread.
    private func play(data: Data, volume: Float, fileName: String, packName: String) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.volume = volume
            player.prepareToPlay()
            activePlayers.append(player)

            if player.play() {
                onLog?(String(format: "Playing %@ from %@ at volume %.2f", fileName, packName, volume))
                let dur = max(player.duration, 0.25)
                DispatchQueue.main.asyncAfter(deadline: .now() + dur + 0.15) { [weak self, weak player] in
                    guard let self, let p = player else { return }
                    self.activePlayers.removeAll { $0 === p }
                }
            } else {
                onLog?("Playback did not start: \(fileName)")
                activePlayers.removeAll { $0 === player }
            }
        } catch {
            onLog?("Player error: \(fileName) — \(error.localizedDescription)")
        }
    }
}
