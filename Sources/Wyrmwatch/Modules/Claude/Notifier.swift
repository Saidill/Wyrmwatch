import AppKit
import AVFoundation
import UserNotifications

final class Notifier {
    static let shared = Notifier()

    static let chime = "Chime"

    static let systemSounds: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []
        return files.map { ($0 as NSString).deletingPathExtension }.sorted()
    }()

    static var allSounds: [String] { [chime] + systemSounds }

    /// UNUserNotificationCenter crashes when the binary isn't inside an .app bundle (e.g. `swift run`). While testing
    /// itself the app doesn't notify either: a copy under another name would ask for permission.
    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil && !AppModels.testing }

    private lazy var chimePlayer: AVAudioPlayer? = try? AVAudioPlayer(data: Self.makeChimeWAV())
    private lazy var alarmPlayer: AVAudioPlayer? = try? AVAudioPlayer(data: Self.makeAlarmWAV())

    private init() {
        UserDefaults.standard.register(defaults: [
            Settings.soundKey: Self.chime,
            Settings.soundEnabledKey: true,
            Settings.notifyKey: true,
            Settings.limitAlertsKey: true,
            Settings.limitThresholdKey: 80,
            Settings.resetPingKey: true,
        ])
        if canNotify {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    func playSound(_ name: String? = nil) {
        let name = name ?? UserDefaults.standard.string(forKey: Settings.soundKey) ?? Self.chime
        if name == Self.chime {
            chimePlayer?.currentTime = 0
            chimePlayer?.play()
        } else {
            NSSound(named: NSSound.Name(name))?.play()
        }
    }

    /// A short timer alarm (two sets of three quick beeps, about 1.2 s): a Pomodoro phase has run out.
    func playAlarm() {
        alarmPlayer?.currentTime = 0
        // Not in the self-test: play() blocks the main thread while the audio system is busy, and a stalled audio
        // device once hung a whole test run there.
        guard !CommandLine.arguments.contains("--selftest") else { return }
        alarmPlayer?.play()
    }

    func taskFinished(_ sessionName: String, banner: Bool = true) {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Settings.soundEnabledKey) { playSound() }
        guard banner, defaults.bool(forKey: Settings.notifyKey) else { return }
        notify(title: "Claude is done", body: "\(sessionName) finished and is waiting for you.")
    }

    /// Shows a notification now, or at `date` when given. Reusing an `id` replaces the pending one.
    func notify(id: String = UUID().uuidString, title: String, body: String, at date: Date? = nil, sound: Bool = false) {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        let trigger = date.map {
            UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: $0),
                repeats: false)
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func cancel(id: String) {
        guard canNotify else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Soft two-note bell (A5 then E6): sine partials with exponential decay, as an in-memory 16-bit mono WAV.
    private static func makeChimeWAV() -> Data {
        let sampleRate = 44_100
        let duration = 1.1
        let notes: [(freq: Double, start: Double)] = [(880.0, 0), (1318.51, 0.11)]
        var samples = [Double](repeating: 0, count: Int(duration * Double(sampleRate)))
        for note in notes {
            let offset = Int(note.start * Double(sampleRate))
            for i in 0..<(samples.count - offset) {
                let t = Double(i) / Double(sampleRate)
                let attack = min(1, t / 0.004)
                let body = sin(2 * .pi * note.freq * t) * exp(-t * 5.5)
                let shimmer = 0.25 * sin(2 * .pi * note.freq * 2.01 * t) * exp(-t * 9)
                samples[offset + i] += attack * (body + shimmer)
            }
        }
        return wav(samples, sampleRate: sampleRate, gain: 0.32)
    }

    /// Kitchen-timer beeps (C6) with soft edges, so they're clear without being harsh.
    private static func makeAlarmWAV() -> Data {
        let sampleRate = 44_100
        let beep = 0.09, gap = 0.07, pause = 0.28
        var starts: [Double] = []
        for set in 0..<2 {
            for i in 0..<3 { starts.append(Double(set) * (3 * (beep + gap) + pause) + Double(i) * (beep + gap)) }
        }
        let duration = (starts.last ?? 0) + beep + 0.05
        var samples = [Double](repeating: 0, count: Int(duration * Double(sampleRate)))
        for start in starts {
            let offset = Int(start * Double(sampleRate))
            for i in 0..<Int(beep * Double(sampleRate)) where offset + i < samples.count {
                let t = Double(i) / Double(sampleRate)
                let edge = min(1, t / 0.006, (beep - t) / 0.012)
                samples[offset + i] += edge * (sin(2 * .pi * 1046.5 * t) + 0.3 * sin(2 * .pi * 2093 * t))
            }
        }
        return wav(samples, sampleRate: sampleRate, gain: 0.28)
    }

    /// 16-bit mono WAV in memory.
    private static func wav(_ samples: [Double], sampleRate: Int, gain: Double) -> Data {
        let pcm = samples.map { Int16(max(-1, min(1, $0 * gain)) * Double(Int16.max)) }

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = pcm.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(byteCount))
        pcm.forEach { append($0) }
        return data
    }
}
