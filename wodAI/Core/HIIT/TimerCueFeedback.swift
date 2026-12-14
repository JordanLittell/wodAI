//
//  TimerCueFeedback.swift
//  wodAI
//
//  The sounds (and haptics) a metcon's clock makes so the athlete doesn't have
//  to look at the phone: a short low beep on each of the last seconds of the
//  get-ready countdown and of every interval, then a longer, higher beep the
//  moment the next interval starts (`TimerCue`, decided by `WodTimerConfig`).
//
//  The tones are synthesized here, so no audio asset is bundled. They play
//  through the `.playback` category, so they're heard with the ringer
//  switched off. The audio session is only active around a run of beeps,
//  with `.duckOthers`: the athlete's music dips (by however much iOS ducks)
//  from the first tick until just after "go", then comes back up.
//

import Foundation
import UIKit
import AVFoundation

final class TimerCueFeedback {
    private let tickHaptic = UIImpactFeedbackGenerator(style: .light)
    private let goHaptic = UINotificationFeedbackGenerator()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    /// A short A5 for the countdown; "go" is a fifth higher (E6) and held.
    private lazy var tickTone = Self.tone(hertz: 880, seconds: 0.16, decay: 0.12, format: format)
    private lazy var goTone = Self.tone(hertz: 1318.5, seconds: 0.7, decay: 0.6, format: format)

    /// A run (get-ready countdown or clock) is under way, so cues sound.
    private var isRunning = false
    /// The audio session is active, ducking other audio.
    private var isActive = false
    private var pendingRelease: DispatchWorkItem?

    /// How long the music stays down after a beep: past the gap to the next
    /// tick, and past the end of the "go".
    private static let holdAfterTick: TimeInterval = 1.5
    private static let holdAfterGo: TimeInterval = 0.8

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    /// Call when the get-ready countdown begins, and on resume.
    func start() {
        isRunning = true
        pendingRelease?.cancel()
        pendingRelease = nil
        tickHaptic.prepare()
        goHaptic.prepare()
    }

    func play(_ cue: TimerCue) {
        switch cue {
        case .tick:
            tickHaptic.impactOccurred()
            tickHaptic.prepare()
        case .go:
            goHaptic.notificationOccurred(.success)
        }
        guard isRunning, let buffer = cue == .go ? goTone : tickTone, activate() else { return }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
        releaseAudio(after: cue == .go ? Self.holdAfterGo : Self.holdAfterTick)
    }

    /// A haptic tap with no sound, for the early seconds of the get-ready
    /// countdown.
    func tap() {
        tickHaptic.impactOccurred()
        tickHaptic.prepare()
    }

    /// The run ended or paused: no more cues, and the music comes back up
    /// after `delay` (so a last beep, time's up, isn't cut off).
    func stop(after delay: TimeInterval = 0) {
        isRunning = false
        releaseAudio(after: delay)
    }

    /// Turns on the audio session, ducking the music, if it isn't on yet.
    private func activate() -> Bool {
        do {
            if !isActive {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: [.duckOthers])
                try session.setActive(true)
                isActive = true
            }
            // Also restarts after a route change (headphones in or out).
            if !engine.isRunning { try engine.start() }
            return true
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "TimerCueFeedback.activate"])
            return false
        }
    }

    private func releaseAudio(after delay: TimeInterval) {
        pendingRelease?.cancel()
        let release = DispatchWorkItem { [weak self] in self?.release() }
        pendingRelease = release
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: release)
    }

    /// Stops the engine and lets the music come back up.
    private func release() {
        pendingRelease = nil
        guard isActive else { return }
        isActive = false
        player.stop()
        engine.stop()
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "TimerCueFeedback.release"])
        }
    }

    /// A clean interval-timer beep with some body: the note plus a little of
    /// its 2nd and 3rd harmonics, and a copy detuned by 0.3% that slowly
    /// beats against it so it doesn't sound like a test tone. It swells in
    /// over 6 ms (no click), dies away over `decay` seconds, and fades out
    /// over its last 10 ms. Scaled so its loudest sample is 0.8.
    private static func tone(hertz: Double, seconds: Double, decay: Double,
                             format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(seconds * rate)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let partials: [(ratio: Double, level: Double)] = [(1, 1), (2, 0.25), (3, 0.1), (1.003, 0.5)]
        let attack = 0.006
        let tail = 0.01
        var peak: Float = 0
        for frame in 0..<Int(frames) {
            let time = Double(frame) / rate
            let envelope = min(1, time / attack, (seconds - time) / tail) * exp(-time / decay)
            let wave = partials.reduce(0) { $0 + $1.level * sin(2 * .pi * hertz * $1.ratio * time) }
            samples[frame] = Float(envelope * wave)
            peak = max(peak, abs(samples[frame]))
        }
        if peak > 0 {
            for frame in 0..<Int(frames) { samples[frame] *= 0.8 / peak }
        }
        return buffer
    }
}
