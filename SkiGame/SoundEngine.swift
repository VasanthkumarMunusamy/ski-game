import AVFoundation

/// Procedural audio: filtered wind noise that rises with speed,
/// plus simple synthesized beeps/thuds. No audio files needed.
final class SoundEngine {
    static let shared = SoundEngine()

    var isMuted = false {
        didSet { windGain?.outputVolume = isMuted ? 0 : currentWindGain }
    }

    private let engine = AVAudioEngine()
    private var windPlayer: AVAudioPlayerNode?
    private var windGain: AVAudioMixerNode?
    private var fxPlayer: AVAudioPlayerNode?
    private var currentWindGain: Float = 0
    private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true

        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)

        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!

        // Wind: looping white-noise buffer through a low-pass filter.
        let wind = AVAudioPlayerNode()
        let filter = AVAudioUnitEQ(numberOfBands: 1)
        filter.bands[0].filterType = .lowPass
        filter.bands[0].frequency = 700
        let gain = AVAudioMixerNode()
        gain.outputVolume = 1
        engine.attach(wind)
        engine.attach(filter)
        engine.attach(gain)
        engine.connect(wind, to: filter, format: format)
        engine.connect(filter, to: gain, format: format)
        engine.connect(gain, to: engine.mainMixerNode, format: format)
        windPlayer = wind
        windGain = gain

        if let noise = makeNoiseBuffer(format: format, seconds: 2) {
            wind.scheduleBuffer(noise, at: nil, options: .loops)
        }

        // One-shot effects player.
        let fx = AVAudioPlayerNode()
        engine.attach(fx)
        engine.connect(fx, to: engine.mainMixerNode, format: format)
        fxPlayer = fx

        do {
            try engine.start()
            wind.play()
            fx.play()
        } catch {
            started = false
        }
    }

    /// speedFraction: 0 (stopped) ... 1 (full speed)
    func setSpeedFraction(_ fraction: Double) {
        currentWindGain = Float(min(max(fraction, 0), 1)) * 0.55
        if !isMuted {
            windGain?.outputVolume = currentWindGain
        }
    }

    func beep(frequency: Double = 880, duration: Double = 0.12) {
        playTone(frequency: frequency, duration: duration, volume: 0.35)
    }

    func crash() {
        playTone(frequency: 90, duration: 0.35, volume: 0.6)
    }

    func whoosh() {
        // Filtered-noise sweep for near misses.
        guard started, !isMuted, let fx = fxPlayer else { return }
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let frames = AVAudioFrameCount(format.sampleRate * 0.28)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        var last: Float = 0
        for i in 0..<Int(frames) {
            let progress = Float(i) / Float(frames)
            let envelope = sin(progress * .pi)
            let white = Float.random(in: -1...1)
            last = last * 0.55 + white * 0.45
            channel[i] = last * envelope * 0.7
        }
        fx.scheduleBuffer(buffer, at: nil, options: [])
        if !fx.isPlaying { fx.play() }
    }

    func roar() {
        playTone(frequency: 65, duration: 0.7, volume: 0.7)
        playTone(frequency: 98, duration: 0.7, volume: 0.5)
    }

    func land() {
        playTone(frequency: 180, duration: 0.15, volume: 0.3)
    }

    // MARK: - Synthesis helpers

    private func makeNoiseBuffer(format: AVAudioFormat, seconds: Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var last: Float = 0
        for i in 0..<Int(frames) {
            // Slightly smoothed noise sounds more like wind than static.
            let white = Float.random(in: -1...1)
            last = last * 0.72 + white * 0.28
            channel[i] = last * 1.6
        }
        return buffer
    }

    private func playTone(frequency: Double, duration: Double, volume: Float) {
        guard started, !isMuted, let fx = fxPlayer else { return }
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let frames = AVAudioFrameCount(format.sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / format.sampleRate
            let envelope = 1.0 - Double(i) / Double(frames)
            channel[i] = Float(sin(2 * Double.pi * frequency * t) * envelope) * volume
        }
        fx.scheduleBuffer(buffer, at: nil, options: [])
        if !fx.isPlaying { fx.play() }
    }
}
