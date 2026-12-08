import AVFoundation
import Foundation
import os

/// Real-time synthesiser: warm triangle/sine, filtered warm-saw, filtered polyBLEP square, and LFSR-noise voices with hall reverb.
final class AudioEngine {
    enum Wave: UInt8 { case square, triangle, sine, warmSaw, noise, periodic }

    struct Voice {
        var active = false
        var wave: Wave = .square
        var delay: Double = 0
        var t: Double = 0
        var dur: Double = 0.1
        var f0: Double = 440
        var f1: Double = 440
        var vol: Double = 0.2
        var attack: Double = 0.002
        var curve: Double = 1
        var duty: Double = 0.5
        var phase: Double = 0
        var lfsr: UInt16 = 0x4000
        var noiseOut: Double = 1
        var pan: Double = 0
        var vib: Double = 0
        var vibRate: Double = 0
        var lp: Double = 0
        var lpCoef: Double = 0.6
    }

    struct Note {
        var midi: Int     // 0 = rest, -1 = hold
    }

    // Continuous controls written by the game thread (benign races on doubles).
    var thrustLevel: Double = 0
    var shieldOn = false
    var tractorOn = false
    var alarmOn = false
    var fuelFlowOn = false
    var masterMuted = false
    var musicVolume: Double = 0.55

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let reverb = AVAudioUnitReverb()
    private let lock = OSAllocatedUnfairLock()
    private var pending: [Voice] = []
    private var voices = [Voice](repeating: Voice(), count: 32)
    private let sampleRate: Double = 48_000

    // Continuous oscillator state (audio thread only)
    private var thrustSmooth = 0.0
    private var thrustLfsr: UInt16 = 0x2B1
    private var thrustAcc = 0.0
    private var thrustBit = 1.0
    private var thrustLp = 0.0
    private var thrustLp2 = 0.0
    private var humPhase = 0.0
    private var humLevel = 0.0
    private var beamPhase = 0.0
    private var beamLevel = 0.0
    private var alarmPhase = 0.0
    private var alarmT = 0.0
    private var alarmLevel = 0.0
    private var flowPhase = 0.0
    private var flowLevel = 0.0

    // Music sequencer (audio thread only)
    private var song: Song?
    private var songStep = 0
    private var stepClock = 0.0
    private var songLoop = true
    private var pendingSong: (Song?, Bool)?
    private var musicVoices = [MusicVoice](repeating: MusicVoice(), count: 4)

    private(set) var running = false

    init() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        source = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frames: Int(frameCount), abl: abl)
            return noErr
        }
        engine.attach(source)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 16
        engine.connect(source, to: reverb, format: fmt)
        engine.connect(reverb, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
    }

    func start() {
        guard !running else { return }
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Centipede: audio unavailable: \(error)")
        }
    }

    // MARK: Triggering

    func play(_ v: Voice) {
        guard !masterMuted else { return }
        lock.withLock {
            if pending.count < 64 { pending.append(v) }
        }
    }

    func playSong(_ s: Song?, loop: Bool) {
        lock.withLock { pendingSong = (s, loop) }
    }

    // Sound designs ------------------------------------------------------------

    func thorn(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.07, f0: 1150, f1: 500, vol: 0.11, curve: 1.4, pan: pan, lpCoef: 0.35))
    }

    func podHit(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.05, f0: 5200, f1: 2600, vol: 0.06, curve: 2, pan: pan, lpCoef: 0.35))
    }

    func podBurst(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.18, f0: 4200, f1: 750, vol: 0.12, curve: 1.6, pan: pan, lpCoef: 0.35))
        play(Voice(active: true, wave: .triangle, dur: 0.10, f0: 380, f1: 190, vol: 0.08, pan: pan, lpCoef: 0.35))
    }

    func wyrmHit(head: Bool, pan: Double) {
        play(Voice(active: true, wave: .noise, dur: head ? 0.4 : 0.22, f0: head ? 2800 : 4200, f1: 260, vol: head ? 0.24 : 0.16, curve: 1.6,
                   pan: pan, lpCoef: 0.32))
        play(Voice(active: true, wave: .triangle, dur: 0.12, f0: head ? 240 : 360, f1: head ? 90 : 180, vol: 0.11, pan: pan,
                   lpCoef: 0.32))
    }

    /// The wyrm's crawl: a warm woodblock pulse whose pitch rises as it nears.
    func wyrmStep(pitch: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.06, f0: 110 * pitch, f1: 95 * pitch, vol: 0.08, curve: 1.2, lpCoef: 0.22))
    }

    func sporedropHit(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.12, f0: 760, f1: 1120, vol: 0.10, pan: pan, lpCoef: 0.35))
    }

    func creatureBurst(big: Bool, pan: Double) {
        play(Voice(active: true, wave: .noise, dur: big ? 0.7 : 0.4, f0: big ? 2800 : 4000, f1: 200, vol: big ? 0.3 : 0.2, curve: 1.6,
                   pan: pan, lpCoef: 0.35))
        play(Voice(active: true, wave: .periodic, dur: 0.4, f0: big ? 120 : 180, f1: 40, vol: 0.12, curve: 1.3, pan: pan, lpCoef: 0.2))
    }

    func bonus(points: Int) {
        let base = points >= 750 ? 523.25 : (points >= 500 ? 440.0 : 392.0)
        for (i, m) in [1.0, 1.25, 1.5].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.05, dur: 0.10, f0: base * m, f1: base * m, vol: 0.10,
                       lpCoef: 0.40))
        }
    }

    func lumenLost(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 1.6, f0: 2200, f1: 120, vol: 0.42, curve: 1.5, pan: pan, lpCoef: 0.32))
        play(Voice(active: true, wave: .triangle, dur: 1.2, f0: 440, f1: 55, vol: 0.16, curve: 0.9, vib: 0.03, vibRate: 9, lpCoef: 0.25))
    }

    /// Warm marimba chime as each pod heals after a lost life.
    func heal(step: Int) {
        let f = 220 * pow(2, Double(step % 24) / 12)
        play(Voice(active: true, wave: .sine, dur: 0.07, f0: f, f1: f, vol: 0.09, lpCoef: 0.45))
    }

    func waveClear() {
        for (i, f) in [261.63, 329.63, 392.00, 523.25, 659.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.06, dur: 0.13, f0: f, f1: f, vol: 0.12, lpCoef: 0.40))
        }
    }

    func extraLife() {
        for (i, f) in [329.63, 392.00, 493.88, 659.25, 493.88, 659.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.07, dur: 0.11, f0: f, f1: f, vol: 0.13, lpCoef: 0.40))
        }
    }

    func menuMove() {
        play(Voice(active: true, wave: .triangle, dur: 0.04, f0: 550, f1: 550, vol: 0.09, lpCoef: 0.40))
    }

    func menuSelect() {
        play(Voice(active: true, wave: .triangle, dur: 0.05, f0: 440, f1: 440, vol: 0.11, lpCoef: 0.40))
        play(Voice(active: true, wave: .triangle, delay: 0.05, dur: 0.09, f0: 660, f1: 660, vol: 0.11, lpCoef: 0.40))
    }

    // MARK: Render (audio thread)

    private func render(frames: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 2,
              let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }

        lock.withLock {
            for v in pending {
                if let i = voices.firstIndex(where: { !$0.active }) { voices[i] = v }
            }
            pending.removeAll(keepingCapacity: true)
            if let ps = pendingSong {
                song = ps.0
                songLoop = ps.1
                songStep = 0
                stepClock = 0
                for i in musicVoices.indices { musicVoices[i].gate = false }
                pendingSong = nil
            }
        }

        let dt = 1.0 / sampleRate
        let muted = masterMuted
        let thrustTarget = muted ? 0 : thrustLevel
        let humTarget = (!muted && shieldOn) ? 1.0 : 0.0
        let beamTarget = (!muted && tractorOn) ? 1.0 : 0.0
        let alarmTarget = (!muted && alarmOn) ? 1.0 : 0.0
        let flowTarget = (!muted && fuelFlowOn) ? 1.0 : 0.0
        let musicVol = muted ? 0 : musicVolume

        for n in 0..<frames {
            var outL = 0.0, outR = 0.0

            // One-shot voices
            for i in voices.indices where voices[i].active {
                var v = voices[i]
                if v.delay > 0 {
                    v.delay -= dt
                    voices[i] = v
                    continue
                }
                let x = v.t / v.dur
                if x >= 1 {
                    v.active = false
                    voices[i] = v
                    continue
                }
                var f = v.f0 * pow(v.f1 / v.f0, x)
                if v.vib > 0 { f *= 1 + v.vib * sin(v.t * v.vibRate * 2 * .pi) }
                var s: Double
                switch v.wave {
                case .square:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = polyBlepSquare(phase: v.phase, inc: f * dt, duty: v.duty)
                case .triangle:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = 1.0 - 4.0 * abs(v.phase - 0.5)
                case .sine:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = sin(v.phase * 2.0 * .pi)
                case .warmSaw:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = 2.0 * v.phase - 1.0
                case .noise, .periodic:
                    v.phase += f * dt
                    while v.phase >= 1 {
                        v.phase -= 1
                        let fb: UInt16
                        if v.wave == .noise {
                            fb = (v.lfsr ^ (v.lfsr >> 1)) & 1
                        } else {
                            fb = v.lfsr & 1
                        }
                        v.lfsr = (v.lfsr >> 1) | (fb << 14)
                        if v.wave == .periodic && v.lfsr == 0 { v.lfsr = 0x4000 }
                        v.noiseOut = (v.lfsr & 1) == 1 ? 1 : -1
                    }
                    s = v.noiseOut
                }
                v.lp += (s - v.lp) * v.lpCoef
                let env = min(1, v.t / v.attack) * pow(1 - x, v.curve)
                let amp = v.lp * env * v.vol
                outL += amp * (1 - max(0, v.pan))
                outR += amp * (1 + min(0, v.pan))
                v.t += dt
                voices[i] = v
            }

            // Engine roar: filtered LFSR noise whose clock follows the throttle
            thrustSmooth += (thrustTarget - thrustSmooth) * 0.0008
            if thrustSmooth > 0.002 {
                thrustAcc += (1800 + 5200 * thrustSmooth) * dt
                while thrustAcc >= 1 {
                    thrustAcc -= 1
                    let fb = (thrustLfsr ^ (thrustLfsr >> 1)) & 1
                    thrustLfsr = (thrustLfsr >> 1) | (fb << 14)
                    thrustBit = (thrustLfsr & 1) == 1 ? 1 : -1
                }
                thrustLp += (thrustBit - thrustLp) * 0.12
                thrustLp2 += (thrustLp - thrustLp2) * 0.2
                let s = thrustLp2 * 0.38 * thrustSmooth
                outL += s
                outR += s
            }

            // Shield hum: warm low triangle
            humLevel += (humTarget - humLevel) * 0.002
            if humLevel > 0.001 {
                let f = 98 * (1 + 0.04 * sin(humPhase * 0.09))
                humPhase += f * dt
                let ph = humPhase - floor(humPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.065 * humLevel
                outL += s
                outR += s
            }

            // Tractor beam: warm warbling tone
            beamLevel += (beamTarget - beamLevel) * 0.003
            if beamLevel > 0.001 {
                let f = 290 + 110 * sin(beamPhase * 0.004)
                beamPhase += f * dt
                let ph = beamPhase - floor(beamPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.055 * beamLevel
                outL += s
                outR += s
            }

            // Fuel flow: warm bubbling arpeggio (octave lower)
            flowLevel += (flowTarget - flowLevel) * 0.003
            if flowLevel > 0.001 {
                let step = Int(alarmT * 24) % 4
                let f = [330.0, 440.0, 495.0, 660.0][step]
                flowPhase += f * dt
                let ph = flowPhase - floor(flowPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.045 * flowLevel
                outL += s
                outR += s
            }

            // Meltdown siren: warm lower two-tone
            alarmT += dt
            alarmLevel += (alarmTarget - alarmLevel) * 0.002
            if alarmLevel > 0.001 {
                let f = Int(alarmT * 3.2) % 2 == 0 ? 370.0 : 277.0
                alarmPhase += f * dt
                let ph = alarmPhase - floor(alarmPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.06 * alarmLevel
                outL += s
                outR += s
            }

            // Music
            if let song {
                stepClock += dt
                if stepClock >= song.stepDuration {
                    stepClock -= song.stepDuration
                    advanceSong(song)
                }
                for i in musicVoices.indices {
                    let s = musicVoices[i].sample(dt: dt) * musicVol
                    outL += s * (1 - max(0, musicVoices[i].pan))
                    outR += s * (1 + min(0, musicVoices[i].pan))
                }
            }

            l[n] = Float(tanh(outL * 1.1))
            r[n] = Float(tanh(outR * 1.1))
        }
    }

    private func advanceSong(_ s: Song) {
        songStep += 1
        if songStep >= s.length {
            if songLoop {
                songStep = 0
            } else {
                song = nil
                for i in musicVoices.indices { musicVoices[i].gate = false }
                return
            }
        }
        for (ch, track) in s.tracks.enumerated() where ch < musicVoices.count {
            let note = track[songStep % track.count]
            if note > 0 {
                musicVoices[ch].trigger(midi: note, config: s.voices[ch])
            } else if note == 0 {
                musicVoices[ch].gate = false
            }
        }
    }

    func startSong(_ s: Song?, loop: Bool) { playSong(s, loop: loop) }

    @inline(__always)
    private func polyBlepSquare(phase: Double, inc: Double, duty: Double) -> Double {
        var v = phase < duty ? 1.0 : -1.0
        v += polyBlep(phase, inc)
        var p2 = phase - duty
        if p2 < 0 { p2 += 1 }
        v -= polyBlep(p2, inc)
        return v
    }

    @inline(__always)
    private func polyBlep(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }
}

// MARK: - Music

struct VoiceConfig {
    var wave: AudioEngine.Wave
    var duty: Double
    var volume: Double
    var decay: Double     // seconds to fall to the sustain level
    var sustain: Double
    var release: Double
    var pan: Double
    var vibrato: Double = 0
    var lpCoef: Double = 0.22
}

struct MusicVoice {
    var gate = false
    var freq = 440.0
    var phase = 0.0
    var level = 0.0
    var t = 0.0
    var cfg = VoiceConfig(wave: .triangle, duty: 0.5, volume: 0, decay: 0.1, sustain: 0.5, release: 0.1, pan: 0)
    var lfsr: UInt16 = 0x4000
    var out = 1.0
    var lp = 0.0
    var pan: Double { cfg.pan }

    mutating func trigger(midi: Int, config: VoiceConfig) {
        cfg = config
        freq = 440 * pow(2, Double(midi - 69) / 12)
        gate = true
        t = 0
    }

    mutating func sample(dt: Double) -> Double {
        if gate {
            let target = t < cfg.decay ? 1 - (1 - cfg.sustain) * (t / cfg.decay) : cfg.sustain
            level += (target - level) * 0.02
        } else {
            level -= level * min(1, dt / max(0.005, cfg.release) * 4)
        }
        t += dt
        if level < 0.0005 { return 0 }
        var f = freq
        if cfg.vibrato > 0 && t > 0.15 { f *= 1 + cfg.vibrato * sin(t * 2 * .pi * 5.5) }
        phase += f * dt
        var s: Double
        switch cfg.wave {
        case .square:
            if phase >= 1 { phase -= floor(phase) }
            var v = phase < cfg.duty ? 1.0 : -1.0
            let inc = f * dt
            func blep(_ t: Double) -> Double {
                if t < inc { let x = t / inc; return x + x - x * x - 1 }
                if t > 1 - inc { let x = (t - 1) / inc; return x * x + x + x + 1 }
                return 0
            }
            v += blep(phase)
            var p2 = phase - cfg.duty
            if p2 < 0 { p2 += 1 }
            v -= blep(p2)
            s = v
        case .triangle:
            if phase >= 1 { phase -= floor(phase) }
            s = 1.0 - 4.0 * abs(phase - 0.5)
        case .sine:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2.0 * .pi)
        case .warmSaw:
            if phase >= 1 { phase -= floor(phase) }
            s = 2.0 * phase - 1.0
        case .noise, .periodic:
            while phase >= 1 {
                phase -= 1
                let fb = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (fb << 14)
                out = (lfsr & 1) == 1 ? 1 : -1
            }
            s = out
        }
        lp += (s - lp) * cfg.lpCoef
        return lp * level * cfg.volume
    }
}

struct Song {
    var stepDuration: Double
    var tracks: [[Int]]
    var voices: [VoiceConfig]
    var length: Int { tracks.map(\.count).max() ?? 0 }

    /// Parses a space-separated note list: "D5", "F#4", "Bb3", "-" holds, "." rests.
    static func parse(_ text: String) -> [Int] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "|" }).map { tok -> Int in
            if tok == "-" { return -1 }
            if tok == "." { return 0 }
            if tok == "x" { return 100 }   // percussion hit
            return midi(String(tok))
        }
    }

    static func midi(_ s: String) -> Int {
        let names: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var chars = Array(s)
        guard let base = names[chars.removeFirst()] else { return 0 }
        var semis = base
        if let c = chars.first, c == "#" { semis += 1; chars.removeFirst() } else if let c = chars.first, c == "b" { semis -= 1; chars.removeFirst() }
        let octave = Int(String(chars)) ?? 4
        return (octave + 1) * 12 + semis
    }

    // Whimsical 3/4 forest marimba waltz in C Major / Lydian at 114 BPM (12 steps per bar x 8 bars = 96 steps).
    static let title: Song = {
        let lead = """
        C4 - E4 - G4 - A4 - G4 - E4 - | B3 - D4 - G4 - F#4 - D4 - B3 - |
        A3 - C4 - F4 - E4 - D4 - C4 - | D4 - E4 - F4 - G4 - - - . . |
        E4 - A4 - G4 - E4 - C4 - A3 - | D4 - F#4 - A4 - G4 - F#4 - D4 - |
        F4 - E4 - D4 - B3 - C4 - D4 - | C4 - G3 - C4 - E4 - C4 - . .
        """
        let bass = """
        C2 - . . . . . . . G2 - . | G1 - . . . . . . . B1 - . |
        F2 - . . . . . . . D2 - . | G1 - . . . . . . . G2 - . |
        A1 - . . . . . . . E2 - . | D2 - . . . . . . . A1 - . |
        G1 - . . . . . . . B1 - . | C2 - . . . . . . . G1 . .
        """
        let stabs = """
        . . . . E3 . . . G3 . . . | . . . . D3 . . . G3 . . . |
        . . . . C3 . . . F3 . . . | . . . . B2 . . . D3 . . . |
        . . . . C3 . . . E3 . . . | . . . . F#3 . . . A3 . . . |
        . . . . D3 . . . F3 . . . | . . . . E3 . . . . . . .
        """
        let brushBar = ". . . . . . . . x . . . |"
        let drums = String(repeating: brushBar + " ", count: 7) + ". . . . . . . . . . . ."
        return Song(
            stepDuration: 60.0 / 114.0 / 4.0,
            tracks: [parse(lead), parse(bass), parse(stabs), parse(drums).map { $0 == 100 ? 96 : $0 }],
            voices: [
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.24, decay: 0.16, sustain: 0.08, release: 0.06, pan: -0.15, vibrato: 0.004, lpCoef: 0.35),
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.22, decay: 0.28, sustain: 0.35, release: 0.08, pan: 0.05, lpCoef: 0.14),
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.14, decay: 0.10, sustain: 0.08, release: 0.05, pan: 0.30, lpCoef: 0.25),
                VoiceConfig(wave: .noise, duty: 0.5, volume: 0.03, decay: 0.03, sustain: 0.0, release: 0.02, pan: 0, lpCoef: 0.12)
            ])
    }()

    static let gameOver: Song = {
        let lead = "G3 - F3 - E3 - Eb3 - D3 - - - C3 - - - - - . . . . . ."
        let bass = "C2 - - - G1 - - - F1 - - - G1 - - - C2 - - - - - . ."
        return Song(stepDuration: 60.0 / 102.0 / 4.0, tracks: [parse(lead), parse(bass)],
                    voices: [VoiceConfig(wave: .sine, duty: 0.5, volume: 0.23, decay: 0.28, sustain: 0.45, release: 0.22, pan: 0, lpCoef: 0.25),
                             VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.19, decay: 0.26, sustain: 0.45, release: 0.20, pan: 0, lpCoef: 0.16)])
    }()
}
