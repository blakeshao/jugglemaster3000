import AVFoundation
import KendamaCore
import QuartzCore

/// One recorded impact, with small pitch changes and a darker attack for
/// light contacts. Prepare all variants when the skin changes, off the hit path.
struct ImpactSound {
    static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let light: [AVAudioPCMBuffer]
    let firm: [AVAudioPCMBuffer]

    static let accent = read("hit-synth")

    private static func read(_ name: String) -> AVAudioPCMBuffer? {
        let bundle: Bundle = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        guard let url = bundle.url(forResource: name, withExtension: "wav", subdirectory: "Artwork/Impacts"),
              let file = try? AVAudioFile(forReading: url), file.processingFormat == Self.format,
              let source = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: source)) != nil, source.frameLength > 1 else {
            NSLog("Could not load impact sound %@", name)
            return nil
        }
        return source
    }

    // Mix before resampling so both layers share pitch, dynamics and a single
    // player. Keep the longer tail, even for very short material recordings.
    private static func layered(_ recording: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
        let accentLength = accent?.frameLength ?? 0
        let length = max(recording.frameLength, accentLength)
        let mix = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: length)!
        mix.frameLength = length
        let hit = recording.floatChannelData![0]
        let synth = accent?.floatChannelData?[0]
        let output = mix.floatChannelData![0]
        // Boost the material's attack independently so the bass and synth
        // can bloom just after the click. Saturate the sum to round off peaks.
        let decay = Float(exp(-1 / (0.018 * format.sampleRate)))
        var attack: Float = 1
        var previous: Float = 0
        for i in 0..<Int(length) {
            let dry = i < recording.frameLength ? hit[i] : 0
            let tone = i < accentLength ? (synth?[i] ?? 0) : 0
            let click = (dry - previous) * 0.46 * attack
            let drive = 0.93 + 2.9 * attack
            output[i] = 0.935 * tanh(drive * (0.90 * dry + click) + 0.72 * tone)
            previous = dry
            attack *= decay
        }
        return mix
    }

    init?(_ material: Skin.Material, _ kind: ImpactEvent.Kind) {
        let contact: String
        switch kind {
        case .ballKen: contact = "catch"
        case .ballGround: contact = "ball"
        case .kenGround: contact = "ken"
        }
        guard let recording = Self.read("\(material)-\(contact)") else { return nil }
        let source = Self.layered(recording)

        // Linear resampling followed by a one-pole low-pass for soft taps.
        func variant(rate: Double, smoothing: Float = 1) -> AVAudioPCMBuffer {
            let count = Int(Double(source.frameLength - 1) / rate)
            let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(count))!
            buffer.frameLength = buffer.frameCapacity
            let input = source.floatChannelData![0]
            let output = buffer.floatChannelData![0]
            var sample: Float = 0
            for i in 0..<count {
                let position = Double(i) * rate
                let j = Int(position)
                let value = input[j] + Float(position - Double(j)) * (input[j + 1] - input[j])
                sample += smoothing * (value - sample)
                output[i] = sample
            }
            return buffer
        }
        light = [variant(rate: 0.96, smoothing: 0.42), variant(rate: 1.02, smoothing: 0.5)]
        firm = [variant(rate: 0.97), source, variant(rate: 1.04)]
    }
}

final class SoundEngine {
    var enabled = true

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var sounds: [ImpactEvent.Kind: ImpactSound] = [:]
    private var attached = false
    private var nextPlayer = 0
    private var lastPlay = [Double](repeating: 0, count: ImpactEvent.Kind.allCases.count)
    private var idleWork: DispatchWorkItem?

    func load(_ material: Skin.Material) {
        for kind in ImpactEvent.Kind.allCases {
            sounds[kind] = ImpactSound(material, kind)
        }
    }

    private func start() -> Bool {
        if !attached {
            // A catch and both floor contacts can arrive in the same frame.
            // Limit the sum once, with a short lookahead to keep hits responsive.
            let bus = AVAudioMixerNode()
            let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
            engine.attach(bus)
            engine.attach(limiter)
            engine.connect(limiter, to: engine.mainMixerNode, format: nil)
            engine.connect(bus, to: limiter, format: nil)
            // Leave headroom for resampling to the device rate after limiting.
            engine.mainMixerNode.outputVolume = 0.93
            AudioUnitSetParameter(limiter.audioUnit, kLimiterParam_AttackTime, kAudioUnitScope_Global, 0, 0.002, 0)
            for _ in 0..<6 {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: bus, format: ImpactSound.format)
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
        guard let sound = sounds[kind], start() else { return }
        lastPlay[k] = now

        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        let variants = speed < 0.85 ? sound.light : sound.firm
        let gain = isLanding ? 0.32 + 0.68 * speed / 2.6 : pow(speed / 2.6, 1.1)
        player.volume = Float(min(1, gain)) * 0.91
        player.pan = Float(max(-1, min(1, pan)) * 0.7)
        player.scheduleBuffer(variants.randomElement()!, at: nil, options: .interrupts)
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
