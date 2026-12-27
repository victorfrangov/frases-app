import AVFoundation
import FrasesCore

/// Plays one recording at a time.
@Observable
final class Player: NSObject, AVAudioPlayerDelegate {
    private(set) var isPlaying = false
    @ObservationIgnored private var audio: AVAudioPlayer?
    /// Switching the audio session on or off can block for a while, so it happens off the main thread, in order.
    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "audio session")

    override init() {
        super.init()
        // A phone call or an alarm stops playback without telling the player's delegate.
        // The system may announce it from any thread, so ask for the main one.
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    /// Call when a screen that plays recordings appears. Other apps' audio gets quieter until `end`.
    func begin() {
        sessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            // .playback is what makes recordings audible with the phone's silent switch on.
            try? session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try? session.setActive(true)
        }
    }

    func end() {
        stop()
        sessionQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func play(_ mp3: Data) throws {
        stop()
        let audio = try AVAudioPlayer(data: mp3, fileTypeHint: AVFileType.mp3.rawValue)
        audio.delegate = self
        self.audio = audio
        isPlaying = audio.play()
    }

    func stop() {
        audio?.stop()
        audio = nil
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            if audio.map(ObjectIdentifier.init) == finished { isPlaying = false }
        }
    }
}
