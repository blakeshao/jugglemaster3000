import AVFoundation
import KendamaCore
import QuartzCore

/// The clack. Each impact is a struck piece of wood: a few damped modes plus
/// a millisecond of noise for the attack, synthesised once at launch and
/// played back with loudness set by how hard the hit was.
final class SoundEngine {
    var enabled = true

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [[AVAudioPCMBuffer]] = []
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var attached = false
    private var nextPlayer = 0
    private var lastPlay = [Double](repeating: 0, count: ImpactEvent.Kind.allCases.count)
    private var idleWork: DispatchWorkItem?

    init() {
        // (frequency Hz, decay s, amplitude) per mode.
        let voices: [(modes: [(Double, Double, Double)], noise: Double, noiseDecay: Double)] = [
            // Ball on ken: a low wooden knock under the bright attack.
            ([(285, 0.038, 0.54), (660, 0.023, 0.36), (1340, 0.021, 1.0), (2510, 0.013, 0.7),
              (3920, 0.008, 0.45), (5650, 0.005, 0.25)], 0.55, 0.0014),
            // ball on the ground: a lower knock
            ([(175, 0.036, 0.48), (330, 0.050, 1.0), (760, 0.030, 0.6), (1540, 0.013, 0.35), (2900, 0.006, 0.15)], 0.40, 0.0026),
            // ken on the ground: hollow rattle
            ([(235, 0.031, 0.48), (590, 0.034, 1.0), (1310, 0.020, 0.6), (2380, 0.011, 0.4), (4100, 0.006, 0.2)], 0.50, 0.0020),
        ]
        for voice in voices {
            buffers.append([0.93, 1.0, 1.08].map { synthesize(voice.modes, pitch: $0, noise: voice.noise, noiseDecay: voice.noiseDecay) })
        }
    }

    private func synthesize(_ modes: [(Double, Double, Double)], pitch: Double, noise: Double, noiseDecay: Double) -> AVAudioPCMBuffer {
        let sr = format.sampleRate
        let count = Int(sr * 0.16)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        buffer.frameLength = AVAudioFrameCount(count)
        let out = buffer.floatChannelData![0]
        var seed: UInt32 = 0x1234_5678
        var peak: Float = 0
        for i in 0..<count {
            let t = Double(i) / sr
            var s = 0.0
            for (f, decay, amp) in modes {
                s += amp * sin(2 * Double.pi * f * pitch * t) * exp(-t / decay)
            }
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let white = Double(seed >> 8) / Double(1 << 24) * 2 - 1
            s += noise * white * exp(-t / noiseDecay)
            s *= min(1, t / 0.0003)  // no click at the very start
            out[i] = Float(s)
            peak = max(peak, abs(out[i]))
        }
        if peak > 0 {
            for i in 0..<count { out[i] *= 0.9 / peak }
        }
        return buffer
    }

    private func start() -> Bool {
        if !attached {
            for _ in 0..<6 {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
                players.append(p)
            }
            attached = true
        }
        if !engine.isRunning {
            do { try engine.start() } catch { return false }
        }
        return true
    }

    /// `speed` is the closing speed of the impact in m/s, `pan` −1…1.
    func play(_ kind: ImpactEvent.Kind, speed: Double, pan: Double, isLanding: Bool) {
        guard enabled, isLanding || speed > 0.10 else { return }
        let now = CACurrentMediaTime()
        let k = kind.rawValue
        if !isLanding && now - lastPlay[k] < 0.030 { return }
        guard start() else { return }
        lastPlay[k] = now

        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        let variants = buffers[k]
        let gain = isLanding ? 0.32 + 0.68 * speed / 2.6 : pow(speed / 2.6, 1.1)
        player.volume = Float(min(1, gain)) * 0.85
        player.pan = Float(max(-1, min(1, pan)) * 0.7)
        player.scheduleBuffer(variants[Int.random(in: 0..<variants.count)], at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }

        // Let the audio hardware go back to sleep when the toy is quiet.
        idleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.players.forEach { $0.stop() }
            self.engine.stop()
        }
        idleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }
}
