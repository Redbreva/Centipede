import AVFoundation
import CentipedeCore
import Foundation
import os

private enum VoiceKind: UInt8 {
    case inactive = 0
    case squareSweep
    case triangleSweep
    case noiseBurst
}

private struct SynthVoice {
    var kind: VoiceKind = .inactive
    var age: Float = 0
    var duration: Float = 0
    var freqStart: Float = 0
    var freqEnd: Float = 0
    var phase: Float = 0
    var filterState: Float = 0
    var filterCutoff: Float = 0.2
    var gain: Float = 0
    var pan: Float = 0
    var lfsr: UInt32 = 0x1FFFF
    var delay: Float = 0
}

private final class AudioSynthKernel: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var sampleRate: Float = 48_000.0
    private var voices: [SynthVoice]
    private var isMuted: Bool = false
    private var masterVolume: Float = 0.8

    // Continuous ambient oscillators
    private var spiderActive: Bool = false
    private var spiderPan: Float = 0
    private var spiderPhase: Float = 0
    private var spiderLfoPhase: Float = 0

    private var scorpionActive: Bool = false
    private var scorpionPan: Float = 0
    private var scorpionPhase: Float = 0
    private var scorpionLfoPhase: Float = 0

    private var ambientLFSR: UInt32 = 0x1A2B3

    init(voiceCount: Int = 32) {
        self.voices = Array(repeating: SynthVoice(), count: voiceCount)
    }

    func setSampleRate(_ rate: Float) {
        os_unfair_lock_lock(&lock)
        sampleRate = max(8_000.0, rate)
        os_unfair_lock_unlock(&lock)
    }

    func setMuted(_ muted: Bool) {
        os_unfair_lock_lock(&lock)
        isMuted = muted
        os_unfair_lock_unlock(&lock)
    }

    func setMasterVolume(_ volume: Float) {
        os_unfair_lock_lock(&lock)
        masterVolume = min(1.0, max(0.0, volume))
        os_unfair_lock_unlock(&lock)
    }

    func updateAmbient(spiderActive: Bool, spiderPan: Float, scorpionActive: Bool, scorpionPan: Float) {
        os_unfair_lock_lock(&lock)
        self.spiderActive = spiderActive
        self.spiderPan = max(-1.0, min(1.0, spiderPan))
        self.scorpionActive = scorpionActive
        self.scorpionPan = max(-1.0, min(1.0, scorpionPan))
        os_unfair_lock_unlock(&lock)
    }

    func trigger(_ event: GameSoundEvent) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        switch event {
        case let .dartFire(pan):
            spawnVoice(kind: .squareSweep, duration: 0.065, freqStart: 1220, freqEnd: 280, gain: 0.14, pan: pan)

        case let .mushroomHit(pan):
            spawnVoice(kind: .triangleSweep, duration: 0.045, freqStart: 320, freqEnd: 170, gain: 0.14, pan: pan)

        case let .mushroomDestroyed(pan):
            spawnVoice(kind: .squareSweep, duration: 0.075, freqStart: 480, freqEnd: 780, gain: 0.16, pan: pan)

        case let .centipedeHit(isHead, pan):
            if isHead {
                spawnVoice(kind: .squareSweep, duration: 0.14, freqStart: 880, freqEnd: 220, gain: 0.24, pan: pan)
                spawnVoice(kind: .noiseBurst, duration: 0.10, freqStart: 400, freqEnd: 150, filterCutoff: 0.28, gain: 0.18, pan: pan)
            } else {
                spawnVoice(kind: .squareSweep, duration: 0.09, freqStart: 620, freqEnd: 250, gain: 0.19, pan: pan)
            }

        case let .centipedeStep(pitch):
            spawnVoice(kind: .triangleSweep, duration: 0.032, freqStart: 105 * pitch, freqEnd: 82 * pitch, gain: 0.08, pan: 0)

        case let .fleaHit(pan):
            spawnVoice(kind: .triangleSweep, duration: 0.12, freqStart: 1400, freqEnd: 480, gain: 0.18, pan: pan)

        case let .fleaKilled(pan):
            spawnVoice(kind: .squareSweep, duration: 0.16, freqStart: 760, freqEnd: 1280, gain: 0.22, pan: pan)

        case let .spiderKilled(points, pan):
            let boost: Float = points >= 900 ? 1.25 : (points >= 600 ? 1.1 : 1.0)
            spawnVoice(kind: .squareSweep, duration: 0.08, freqStart: 620 * boost, freqEnd: 940 * boost, gain: 0.22, pan: pan, delay: 0.0)
            spawnVoice(kind: .squareSweep, duration: 0.12, freqStart: 940 * boost, freqEnd: 1380 * boost, gain: 0.22, pan: pan, delay: 0.08)

        case let .scorpionKilled(pan):
            spawnVoice(kind: .squareSweep, duration: 0.22, freqStart: 1120, freqEnd: 340, gain: 0.25, pan: pan)
            spawnVoice(kind: .noiseBurst, duration: 0.14, freqStart: 500, freqEnd: 140, filterCutoff: 0.22, gain: 0.20, pan: pan)

        case let .playerDeath(pan):
            spawnVoice(kind: .noiseBurst, duration: 0.85, freqStart: 180, freqEnd: 35, filterCutoff: 0.16, gain: 0.48, pan: pan)
            spawnVoice(kind: .squareSweep, duration: 0.65, freqStart: 360, freqEnd: 42, gain: 0.26, pan: pan)

        case let .mushroomRegen(step):
            let freq = min(1400, 420 + Float(step) * 32)
            spawnVoice(kind: .squareSweep, duration: 0.045, freqStart: freq, freqEnd: freq * 1.05, gain: 0.16, pan: 0)

        case .extraLife:
            let notes: [Float] = [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5]
            for (idx, freq) in notes.enumerated() {
                spawnVoice(
                    kind: .squareSweep,
                    duration: idx == notes.count - 1 ? 0.24 : 0.085,
                    freqStart: freq,
                    freqEnd: freq,
                    gain: 0.22,
                    pan: 0,
                    delay: Float(idx) * 0.085
                )
            }

        case .waveClear:
            let notes: [Float] = [440, 554.37, 659.25, 880]
            for (idx, freq) in notes.enumerated() {
                spawnVoice(
                    kind: .squareSweep,
                    duration: 0.09,
                    freqStart: freq,
                    freqEnd: freq,
                    gain: 0.18,
                    pan: 0,
                    delay: Float(idx) * 0.075
                )
            }
        }
    }

    private func spawnVoice(
        kind: VoiceKind,
        duration: Float,
        freqStart: Float,
        freqEnd: Float,
        filterCutoff: Float = 0.2,
        gain: Float,
        pan: Float,
        delay: Float = 0
    ) {
        var slotIndex = voices.firstIndex(where: { $0.kind == .inactive })
        if slotIndex == nil {
            slotIndex = voices.indices.max(by: { voices[$0].age < voices[$1].age })
        }
        guard let idx = slotIndex else { return }

        ambientLFSR = stepLFSR(ambientLFSR)
        voices[idx] = SynthVoice(
            kind: kind,
            age: 0,
            duration: max(0.01, duration),
            freqStart: freqStart,
            freqEnd: freqEnd,
            phase: 0,
            filterState: 0,
            filterCutoff: filterCutoff,
            gain: gain,
            pan: max(-1.0, min(1.0, pan)),
            lfsr: max(1, ambientLFSR),
            delay: max(0, delay)
        )
    }

    @inline(__always)
    private func stepLFSR(_ state: UInt32) -> UInt32 {
        let bit = ((state ^ (state >> 5)) & 1)
        let next = (state >> 1) | (bit << 16)
        return next == 0 ? 0x1FFFF : next
    }

    func render(frameCount: Int, leftPtr: UnsafeMutablePointer<Float>, rightPtr: UnsafeMutablePointer<Float>) {
        os_unfair_lock_lock(&lock)

        let sr = sampleRate
        let invSR = 1.0 / sr
        let master = isMuted ? 0.0 : masterVolume

        for frame in 0..<frameCount {
            var sumL: Float = 0
            var sumR: Float = 0

            for idx in 0..<voices.count {
                if voices[idx].kind == .inactive { continue }

                if voices[idx].delay > 0 {
                    voices[idx].delay -= invSR
                    continue
                }

                voices[idx].age += invSR
                let t = voices[idx].age / voices[idx].duration
                if t >= 1.0 {
                    voices[idx].kind = .inactive
                    continue
                }

                let env = 1.0 - t
                let sample: Float

                switch voices[idx].kind {
                case .inactive:
                    sample = 0

                case .squareSweep:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let sq: Float = voices[idx].phase < 0.5 ? 1.0 : -1.0
                    let smooth = min(1.0, t * 20.0) * env
                    sample = sq * smooth * voices[idx].gain

                case .triangleSweep:
                    let freq = voices[idx].freqStart + (voices[idx].freqEnd - voices[idx].freqStart) * t
                    voices[idx].phase += freq * invSR
                    if voices[idx].phase >= 1.0 { voices[idx].phase -= 1.0 }
                    let tri = 1.0 - 4.0 * fabsf(voices[idx].phase - 0.5)
                    sample = tri * env * voices[idx].gain

                case .noiseBurst:
                    voices[idx].lfsr = stepLFSR(voices[idx].lfsr)
                    let noise = Float(Int32(voices[idx].lfsr & 1) * 2 - 1)
                    let cutoff = voices[idx].filterCutoff * (0.3 + 0.7 * env)
                    voices[idx].filterState += cutoff * (noise - voices[idx].filterState)
                    sample = voices[idx].filterState * powf(env, 0.8) * voices[idx].gain
                }

                let p = voices[idx].pan * 0.72
                sumL += sample * sqrtf(0.5 * (1.0 - p))
                sumR += sample * sqrtf(0.5 * (1.0 + p))
            }

            // Ambient Spider oscillating warble
            if spiderActive {
                spiderLfoPhase += 8.5 * invSR
                if spiderLfoPhase >= 1.0 { spiderLfoPhase -= 1.0 }
                let freq: Float = 360.0 + 130.0 * sinf(spiderLfoPhase * 2.0 * .pi)
                spiderPhase += freq * invSR
                if spiderPhase >= 1.0 { spiderPhase -= 1.0 }
                let tri = 1.0 - 4.0 * fabsf(spiderPhase - 0.5)
                let spSample = tri * 0.055
                let p = spiderPan * 0.72
                sumL += spSample * sqrtf(0.5 * (1.0 - p))
                sumR += spSample * sqrtf(0.5 * (1.0 + p))
            }

            // Ambient Scorpion buzz
            if scorpionActive {
                scorpionLfoPhase += 14.0 * invSR
                if scorpionLfoPhase >= 1.0 { scorpionLfoPhase -= 1.0 }
                let freq: Float = 155.0 + 45.0 * sinf(scorpionLfoPhase * 2.0 * .pi)
                scorpionPhase += freq * invSR
                if scorpionPhase >= 1.0 { scorpionPhase -= 1.0 }
                let sq: Float = scorpionPhase < 0.35 ? 1.0 : -1.0
                let scSample = sq * 0.045
                let p = scorpionPan * 0.72
                sumL += scSample * sqrtf(0.5 * (1.0 - p))
                sumR += scSample * sqrtf(0.5 * (1.0 + p))
            }

            leftPtr[frame] = tanhf(sumL * master * 1.35)
            rightPtr[frame] = tanhf(sumR * master * 1.35)
        }

        os_unfair_lock_unlock(&lock)
    }
}

public final class AudioEngine {
    private let avEngine = AVAudioEngine()
    private let kernel = AudioSynthKernel()
    private var sourceNode: AVAudioSourceNode?
    private var isStarted = false

    public var isMuted: Bool = false {
        didSet { kernel.setMuted(isMuted) }
    }

    public var volume: Float = 0.8 {
        didSet { kernel.setMasterVolume(volume) }
    }

    public init() {
        setupAudioGraph()
    }

    deinit {
        avEngine.stop()
    }

    private func setupAudioGraph() {
        let outputFormat = avEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48_000.0
        kernel.setSampleRate(Float(sampleRate))

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: false
        ) else {
            return
        }

        let synthKernel = kernel
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let leftData = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightData = abl[1].mData?.assumingMemoryBound(to: Float.self)
            else {
                return noErr
            }
            synthKernel.render(frameCount: Int(frameCount), leftPtr: leftData, rightPtr: rightData)
            return noErr
        }

        self.sourceNode = node
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: format)

        do {
            try avEngine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    public func ensureStarted() {
        guard !isStarted else { return }
        do {
            try avEngine.start()
            isStarted = true
        } catch {
            // Unavailable in headless environment
        }
    }

    public func process(events: [GameSoundEvent], spiderActive: Bool, spiderPan: Float, scorpionActive: Bool, scorpionPan: Float) {
        kernel.updateAmbient(
            spiderActive: spiderActive,
            spiderPan: spiderPan,
            scorpionActive: scorpionActive,
            scorpionPan: scorpionPan
        )
        for event in events {
            kernel.trigger(event)
        }
    }

    public func silenceAmbient() {
        kernel.updateAmbient(spiderActive: false, spiderPan: 0, scorpionActive: false, scorpionPan: 0)
    }
}
