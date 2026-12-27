// Fast studio cue renderer for Warming House Hockey.
// Renders short broadcast/UI instrument cues (chime, countdown, power) using
// macOS CoreAudio AVAudioEngine + Apple's Roland GS wavetable soundbank
// (gs_instruments.dls) in offline manual rendering mode.
//
// Build & run from repo root (takes < 1s):
//   swiftc -O audio/build_cues.swift -o /tmp/whh_cues && /tmp/whh_cues audio

import AVFoundation
import Foundation

let audioDir = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    : URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("audio")
let soundbankURL = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")
let sampleRate: Double = 44100.0

struct NoteEvent {
    let startSec: Double
    let durationSec: Double
    let note: UInt8
    let velocity: UInt8
    let channel: UInt8
}

struct StemSpec {
    let program: UInt8
    let isPercussion: Bool
    let volume: Float
    let pan: Float
    let reverbWet: Float
    let events: [NoteEvent]
}

func renderStem(_ spec: StemSpec, totalSeconds: Double, reverbPreset: AVAudioUnitReverbPreset = .mediumHall2) throws -> ([Float], [Float]) {
    let engine = AVAudioEngine()
    let sampler = AVAudioUnitSampler()
    let reverb = AVAudioUnitReverb()
    reverb.loadFactoryPreset(reverbPreset)
    reverb.wetDryMix = spec.reverbWet

    engine.attach(sampler)
    engine.attach(reverb)

    let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
    engine.connect(sampler, to: reverb, format: format)
    engine.connect(reverb, to: engine.mainMixerNode, format: format)

    let bankMSB = UInt8(spec.isPercussion ? kAUSampler_DefaultPercussionBankMSB : kAUSampler_DefaultMelodicBankMSB)
    try sampler.loadSoundBankInstrument(
        at: soundbankURL,
        program: spec.program,
        bankMSB: bankMSB,
        bankLSB: UInt8(kAUSampler_DefaultBankLSB)
    )
    sampler.pan = spec.pan
    engine.mainMixerNode.outputVolume = spec.volume

    let maxChunk: AVAudioFrameCount = 512
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: maxChunk)
    try engine.start()

    let totalFrames = Int(ceil(totalSeconds * sampleRate))
    var left = [Float](repeating: 0, count: totalFrames)
    var right = [Float](repeating: 0, count: totalFrames)

    struct Scheduled {
        let frame: Int
        let on: Bool
        let note: UInt8
        let vel: UInt8
        let ch: UInt8
    }
    var timeline: [Scheduled] = []
    for ev in spec.events {
        let f0 = max(0, Int(ev.startSec * sampleRate))
        let f1 = max(f0 + 1, Int((ev.startSec + ev.durationSec) * sampleRate))
        timeline.append(Scheduled(frame: f0, on: true, note: ev.note, vel: ev.velocity, ch: ev.channel))
        timeline.append(Scheduled(frame: f1, on: false, note: ev.note, vel: 0, ch: ev.channel))
    }
    timeline.sort { a, b in
        if a.frame != b.frame { return a.frame < b.frame }
        return !a.on && b.on
    }

    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxChunk)!
    var cursor = 0
    var evIdx = 0

    while cursor < totalFrames {
        while evIdx < timeline.count && timeline[evIdx].frame <= cursor {
            let e = timeline[evIdx]
            if e.on {
                sampler.startNote(e.note, withVelocity: e.vel, onChannel: e.ch)
            } else {
                sampler.stopNote(e.note, onChannel: e.ch)
            }
            evIdx += 1
        }
        var step = min(Int(maxChunk), totalFrames - cursor)
        if evIdx < timeline.count {
            let untilNext = timeline[evIdx].frame - cursor
            if untilNext > 0 && untilNext < step { step = untilNext }
        }
        let status = try engine.renderOffline(AVAudioFrameCount(step), to: buffer)
        if status == .success, let ch = buffer.floatChannelData {
            let n = Int(buffer.frameLength)
            for i in 0..<n where cursor + i < totalFrames {
                left[cursor + i] = ch[0][i]
                right[cursor + i] = ch[1][i]
            }
            cursor += n
        } else {
            cursor += step
        }
    }
    engine.stop()
    return (left, right)
}

func mixStems(_ stems: [StemSpec], totalSeconds: Double, reverbPreset: AVAudioUnitReverbPreset = .mediumHall2) throws -> ([Float], [Float]) {
    let totalFrames = Int(ceil(totalSeconds * sampleRate))
    var left = [Float](repeating: 0, count: totalFrames)
    var right = [Float](repeating: 0, count: totalFrames)
    for stem in stems {
        let (sl, sr) = try renderStem(stem, totalSeconds: totalSeconds, reverbPreset: reverbPreset)
        let n = min(totalFrames, sl.count)
        for i in 0..<n {
            left[i] += sl[i]
            right[i] += sr[i]
        }
    }
    return (left, right)
}

func writeStereoWAV(url: URL, left: [Float], right: [Float], peakTarget: Float = 0.88) throws {
    let count = min(left.count, right.count)
    var maxAbs: Float = 1e-6
    for i in 0..<count {
        let a = abs(left[i])
        let b = abs(right[i])
        if a > maxAbs { maxAbs = a }
        if b > maxAbs { maxAbs = b }
    }
    let scale = peakTarget / maxAbs
    var pcm = [Int16](repeating: 0, count: count * 2)
    for i in 0..<count {
        let lv = left[i] * scale * 32767.0
        let rv = right[i] * scale * 32767.0
        pcm[i * 2] = Int16(max(-32767.0, min(32767.0, lv)))
        pcm[i * 2 + 1] = Int16(max(-32767.0, min(32767.0, rv)))
    }
    var data = Data(capacity: 44 + count * 4)
    func putU32(_ v: UInt32) { var le = v.littleEndian; data.append(Data(bytes: &le, count: 4)) }
    func putU16(_ v: UInt16) { var le = v.littleEndian; data.append(Data(bytes: &le, count: 2)) }
    let dataSize = UInt32(count * 4)
    data.append("RIFF".data(using: .ascii)!)
    putU32(36 + dataSize)
    data.append("WAVE".data(using: .ascii)!)
    data.append("fmt ".data(using: .ascii)!)
    putU32(16); putU16(1); putU16(2)
    putU32(UInt32(sampleRate)); putU32(UInt32(sampleRate) * 4); putU16(4); putU16(16)
    data.append("data".data(using: .ascii)!)
    putU32(dataSize)
    pcm.withUnsafeBytes { data.append(contentsOf: $0) }
    try data.write(to: url)
}

// 1. chime.wav: Warm acoustic vibraphone + celesta A5 -> D6 drill rep chime (0.95s stereo).
do {
    let stems: [StemSpec] = [
        // Vibraphone (GM 11)
        StemSpec(program: 11, isPercussion: false, volume: 0.92, pan: -0.15, reverbWet: 28, events: [
            NoteEvent(startSec: 0.005, durationSec: 0.35, note: 81, velocity: 98, channel: 0), // A5
            NoteEvent(startSec: 0.115, durationSec: 0.72, note: 86, velocity: 112, channel: 0), // D6
            NoteEvent(startSec: 0.118, durationSec: 0.68, note: 74, velocity: 64, channel: 0), // D5 warmth
        ]),
        // Celesta (GM 8) shimmer
        StemSpec(program: 8, isPercussion: false, volume: 0.45, pan: 0.18, reverbWet: 34, events: [
            NoteEvent(startSec: 0.008, durationSec: 0.32, note: 81, velocity: 78, channel: 1),
            NoteEvent(startSec: 0.117, durationSec: 0.70, note: 86, velocity: 92, channel: 1),
        ]),
    ]
    let (l, r) = try mixStems(stems, totalSeconds: 0.98, reverbPreset: .mediumHall2)
    try writeStereoWAV(url: audioDir.appendingPathComponent("chime_raw.wav"), left: l, right: r)
    print("Rendered chime_raw.wav")
}

// 2. countdown.wav: Crisp broadcast marimba + studio woodblock final-10s pulse (0.16s stereo).
do {
    let stems: [StemSpec] = [
        // Marimba (GM 12) warm low-mid knock
        StemSpec(program: 12, isPercussion: false, volume: 0.90, pan: -0.05, reverbWet: 12, events: [
            NoteEvent(startSec: 0.002, durationSec: 0.10, note: 74, velocity: 108, channel: 0), // D5
        ]),
        // Woodblock (GM 115) crisp broadcast tick
        StemSpec(program: 115, isPercussion: false, volume: 0.72, pan: 0.06, reverbWet: 10, events: [
            NoteEvent(startSec: 0.002, durationSec: 0.09, note: 74, velocity: 102, channel: 1),
        ]),
    ]
    let (l, r) = try mixStems(stems, totalSeconds: 0.18, reverbPreset: .smallRoom)
    try writeStereoWAV(url: audioDir.appendingPathComponent("countdown_raw.wav"), left: l, right: r)
    print("Rendered countdown_raw.wav")
}

// 3. power.wav: Stadium NHL Brass Section + Timpani + Crash Cymbal power-play swell (1.25s stereo).
do {
    let stems: [StemSpec] = [
        // Brass Section (GM 61) triumphant D-power-chord fifth -> octave hit
        StemSpec(program: 61, isPercussion: false, volume: 0.92, pan: 0.0, reverbWet: 32, events: [
            NoteEvent(startSec: 0.01, durationSec: 0.14, note: 50, velocity: 104, channel: 0), // D3
            NoteEvent(startSec: 0.01, durationSec: 0.14, note: 57, velocity: 104, channel: 0), // A3
            NoteEvent(startSec: 0.12, durationSec: 0.90, note: 50, velocity: 118, channel: 0), // D3
            NoteEvent(startSec: 0.12, durationSec: 0.90, note: 57, velocity: 116, channel: 0), // A3
            NoteEvent(startSec: 0.12, durationSec: 0.90, note: 62, velocity: 122, channel: 0), // D4
            NoteEvent(startSec: 0.12, durationSec: 0.90, note: 66, velocity: 110, channel: 0), // F#4
        ]),
        // Timpani (GM 47) chest-thumping arena drum hit
        StemSpec(program: 47, isPercussion: false, volume: 1.0, pan: -0.1, reverbWet: 28, events: [
            NoteEvent(startSec: 0.01, durationSec: 0.16, note: 45, velocity: 108, channel: 1), // A2 pickup
            NoteEvent(startSec: 0.12, durationSec: 0.85, note: 38, velocity: 127, channel: 1), // D2 boom
        ]),
        // Percussion kit: Kick + Crash Cymbal
        StemSpec(program: 0, isPercussion: true, volume: 0.72, pan: 0.15, reverbWet: 34, events: [
            NoteEvent(startSec: 0.12, durationSec: 0.95, note: 49, velocity: 104, channel: 9), // Crash 1
            NoteEvent(startSec: 0.12, durationSec: 0.25, note: 36, velocity: 120, channel: 9), // Bass drum
        ]),
    ]
    let (l, r) = try mixStems(stems, totalSeconds: 1.30, reverbPreset: .largeHall2)
    try writeStereoWAV(url: audioDir.appendingPathComponent("power_raw.wav"), left: l, right: r)
    print("Rendered power_raw.wav")
}

// 4. cannon_timpani.wav: Sub-bass timpani punch layer for Arcade Cannon shot (0.45s stereo).
do {
    let stems: [StemSpec] = [
        StemSpec(program: 47, isPercussion: false, volume: 1.0, pan: 0.0, reverbWet: 14, events: [
            NoteEvent(startSec: 0.002, durationSec: 0.35, note: 36, velocity: 127, channel: 0), // C2 sub slam
        ]),
    ]
    let (l, r) = try mixStems(stems, totalSeconds: 0.48, reverbPreset: .smallRoom)
    try writeStereoWAV(url: audioDir.appendingPathComponent("cannon_timpani_raw.wav"), left: l, right: r)
    print("Rendered cannon_timpani_raw.wav")
}
