import AVFoundation
import Foundation
import Synchronization

final class PlaybackHolder: Sendable {
    private let player = Mutex<Unchecked<AVAudioPlayer>?>(nil)

    func replace(with new: AVAudioPlayer) {
        let old = player.withLock { current -> AVAudioPlayer? in
            let previous = current?.value
            current = Unchecked(new)
            return previous
        }
        old?.stop()
    }

    func current() -> AVAudioPlayer? {
        player.withLock { $0?.value }
    }

    func unload() -> AVAudioPlayer? {
        player.withLock { current -> AVAudioPlayer? in
            let previous = current?.value
            current = nil
            return previous
        }
    }
}
