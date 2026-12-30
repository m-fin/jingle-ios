import AVFoundation
import Foundation
import JingleCore

/// Plays a bundled wake CAF. The first pass uses the whole file. Later passes loop the
/// arrived section so the quiet opening does not return. The session mixes with Clock.
///
/// Session activation and `AVAudioPlayer` setup run off the main thread. On the
/// simulator those calls can block behind AlarmKit, which would otherwise freeze Stop.
final class ProgressiveAudioEngine {
    private let audioQueue = DispatchQueue(label: "app.jingle.ios.audio", qos: .userInitiated)

    private var players: [AVAudioPlayer] = []
    private var activeIndex = 0
    private var outgoing: AVAudioPlayer?
    private var incoming: AVAudioPlayer?
    private var crossfading = false
    private var crossfadeStarted: Date?
    private var loopStart: TimeInterval = 14
    private let crossfadeDuration: TimeInterval = 0.04

    private var playback = AlarmPlaybackState.idle
    private var rampSeconds: TimeInterval = 60
    private var elapsedBeforePause: TimeInterval = 0
    private var segmentStarted: Date?
    private var volumeTimer: Timer?
    private var stopTimer: Timer?
    private var previewing = false
    /// Bumped whenever playback is torn down so a late session activation cannot start audio.
    private var playbackGeneration = 0

    /// Interruptions update playback state and leave the Live Activity alone.
    var onInterruption: ((PlaybackInterrupt) -> Void)?

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    func playAlarm(tone: WakeTone, rampSeconds: Int, alarmID: String) {
        previewing = false
        stopTimer?.invalidate()
        playback = .ringing(alarmID: alarmID)
        start(tone: tone, rampSeconds: TimeInterval(rampSeconds))
    }

    func playPreview(tone: WakeTone, rampSeconds: Int) {
        previewing = true
        playback = .idle
        let shortened = min(TimeInterval(max(rampSeconds, 1)), 8)
        start(tone: tone, rampSeconds: shortened)
        stopTimer?.invalidate()
        stopTimer = Timer.scheduledTimer(withTimeInterval: 16, repeats: false) { [weak self] _ in
            self?.stopPreview()
        }
    }

    func stopPreview() {
        guard previewing else { return }
        previewing = false
        tearDownPlayback()
    }

    func dismiss() {
        previewing = false
        playback = AlarmPlaybackReducer.reduce(playback, .dismissed)
        tearDownPlayback()
    }

    private func start(tone: WakeTone, rampSeconds: TimeInterval) {
        playbackGeneration += 1
        let generation = playbackGeneration
        self.rampSeconds = rampSeconds
        elapsedBeforePause = 0
        segmentStarted = Date()
        loopStart = tone.loopStart
        crossfading = false
        activeIndex = 0
        guard let url = Self.bundleURL(for: tone) else { return }
        audioQueue.async { [weak self] in
            self?.tearDownPlayers()
        }
        do {
            try configureCategory()
        } catch {
            tearDownPlayback()
            return
        }
        activateSession { [weak self] activated in
            guard let self else { return }
            self.audioQueue.async {
                guard self.playbackGeneration == generation else { return }
                guard activated else {
                    DispatchQueue.main.async { self.tearDownPlayback() }
                    return
                }
                self.startPlayers(url: url)
            }
        }
    }

    private func startPlayers(url: URL) {
        do {
            let first = try AVAudioPlayer(contentsOf: url)
            let second = try AVAudioPlayer(contentsOf: url)
            first.numberOfLoops = 0
            second.numberOfLoops = 0
            first.currentTime = 0
            players = [first, second]
            first.volume = Float(masterGain())
            first.play()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.volumeTimer?.invalidate()
                self.volumeTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in
                    self?.audioQueue.async { self?.tick() }
                }
            }
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.tearDownPlayback()
            }
        }
    }

    static func bundleURL(for tone: WakeTone) -> URL? {
        let name = tone.notificationSoundName as NSString
        return Bundle.main.url(forResource: name.deletingPathExtension, withExtension: name.pathExtension)
    }

    private func configureCategory() throws {
        let configuration = AudioSessionConfiguration.alarmPlayback
        let session = AVAudioSession.sharedInstance()
        var options: AVAudioSession.CategoryOptions = []
        if configuration.mixWithOthers {
            options.insert(.mixWithOthers)
        }
        switch configuration.category {
        case .playback:
            try session.setCategory(.playback, mode: .default, options: options)
        }
    }

    private func activateSession(completion: @escaping (Bool) -> Void) {
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 27.0, *) {
            session.activate(options: []) { activated, _ in
                completion(activated)
            }
        } else {
            audioQueue.async {
                do {
                    try session.setActive(true)
                    completion(true)
                } catch {
                    completion(false)
                }
            }
        }
    }

    private func tick() {
        let master = Float(masterGain())
        guard players.indices.contains(activeIndex) else { return }
        let lead = players[activeIndex]
        if !crossfading {
            lead.volume = master
            let end = lead.duration
            if end > 1, lead.isPlaying, lead.currentTime >= end - crossfadeDuration {
                beginBodyLoop(from: lead, master: master)
            }
        } else if let outgoing, let incoming {
            let elapsed = Date().timeIntervalSince(crossfadeStarted ?? Date())
            let t = min(1, elapsed / crossfadeDuration)
            outgoing.volume = Float(cos(t * .pi / 2)) * master
            incoming.volume = Float(sin(t * .pi / 2)) * master
            if t >= 1 {
                outgoing.stop()
                incoming.volume = master
                if let index = players.firstIndex(where: { $0 === incoming }) {
                    activeIndex = index
                }
                self.outgoing = nil
                self.incoming = nil
                crossfading = false
            }
        }
    }

    /// After the opening rise, keep the arrived body going instead of returning to the start.
    private func beginBodyLoop(from lead: AVAudioPlayer, master: Float) {
        let next = activeIndex == 0 ? 1 : 0
        guard players.indices.contains(next) else { return }
        let follow = players[next]
        let start = min(loopStart, max(0, follow.duration - 1))
        follow.currentTime = start
        follow.volume = 0
        follow.play()
        outgoing = lead
        incoming = follow
        crossfading = true
        crossfadeStarted = Date()
    }

    private func masterGain() -> Double {
        let running = segmentStarted.map { Date().timeIntervalSince($0) } ?? 0
        return WakePlaybackGain.level(elapsed: elapsedBeforePause + running, rampSeconds: rampSeconds)
    }

    private func freezeElapsed() {
        if let segmentStarted {
            elapsedBeforePause += Date().timeIntervalSince(segmentStarted)
        }
        segmentStarted = nil
    }

    private func tearDownPlayers() {
        DispatchQueue.main.async { [weak self] in
            self?.volumeTimer?.invalidate()
            self?.volumeTimer = nil
        }
        players.forEach { $0.stop() }
        players = []
        outgoing = nil
        incoming = nil
        crossfading = false
    }

    private func tearDownPlayback() {
        playbackGeneration += 1
        stopTimer?.invalidate()
        stopTimer = nil
        segmentStarted = nil
        elapsedBeforePause = 0
        audioQueue.async { [weak self] in
            self?.tearDownPlayers()
        }
    }

    @objc private func handleInterruption(_ note: Notification) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.handleInterruption(note)
            }
            return
        }
        guard let info = note.userInfo,
              let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
            return
        }
        switch type {
        case .began:
            let event = PlaybackInterrupt.began
            playback = AlarmPlaybackReducer.reduce(playback, event)
            freezeElapsed()
            audioQueue.async { [weak self] in
                self?.players.forEach { $0.pause() }
            }
            noteInterruption(event)
        case .ended:
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
            let event = PlaybackInterrupt.ended(shouldResume: shouldResume)
            playback = AlarmPlaybackReducer.reduce(playback, event)
            noteInterruption(event)
            guard playback.audioRunning, !playback.dismissed else { return }
            let generation = playbackGeneration
            activateSession { [weak self] activated in
                guard let self else { return }
                self.audioQueue.async {
                    guard activated, self.playbackGeneration == generation else { return }
                    guard self.playback.audioRunning, !self.playback.dismissed else { return }
                    self.segmentStarted = Date()
                    if let incoming = self.incoming, self.crossfading {
                        incoming.play()
                    }
                    if let outgoing = self.outgoing, self.crossfading {
                        outgoing.play()
                    } else if self.players.indices.contains(self.activeIndex) {
                        self.players[self.activeIndex].play()
                    }
                }
            }
        default:
            break
        }
    }

    /// Clock can interrupt the audio session. That must not end the Live Activity.
    private func noteInterruption(_ event: PlaybackInterrupt) {
        if LiveActivityPolicy.shouldEnd(after: event) {
            return
        }
        onInterruption?(event)
    }
}
