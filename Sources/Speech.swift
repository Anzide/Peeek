import AVFoundation
import CryptoKit

enum Accent: String, CaseIterable {
    case american, british

    var label: String {
        switch self {
        case .american: return String(localized: "American")
        case .british: return String(localized: "British")
        }
    }
    var language: String { self == .american ? "en-US" : "en-GB" }
}

enum VoiceSource: String, CaseIterable {
    case oxford, wiktionary, youdao, google, system

    var label: String {
        switch self {
        case .oxford: return "Oxford"
        case .wiktionary: return "Wiktionary"
        case .youdao: return String(localized: "Youdao")
        case .google: return "Google"
        case .system: return String(localized: "macOS (offline)")
        }
    }

    // The service that receives the word. Google hosts the Oxford recordings.
    var recipient: String? {
        switch self {
        case .oxford, .google: return "Google"
        case .wiktionary: return "Wikimedia"
        case .youdao: return VoiceSource.youdao.label
        case .system: return nil
        }
    }

    func url(for word: String, accent: Accent) -> URL? {
        let name = word.lowercased().replacingOccurrences(of: "’", with: "'")
        guard name.contains(where: \.isLetter),
              name.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "'" || $0 == "-") }) else { return nil }
        let american = accent == .american
        switch self {
        case .oxford:
            guard name.allSatisfy(\.isLetter) else { return nil }
            // Names that begin like a Windows device (con, aux, nul, prn) are stored with a leading x.
            let file = ["con", "aux", "nul", "prn"].contains { name.hasPrefix($0) } ? "x" + name : name
            return URL(string: "https://ssl.gstatic.com/dictionary/static/sounds/oxford/\(file)--_\(american ? "us" : "gb")_1.mp3")
        case .wiktionary:
            // AVAudioPlayer cannot play Ogg. Commons keeps an MP3 copy under the MD5 of the file name.
            let file = "En-\(american ? "us" : "uk")-\(name).ogg"
            let hash = Insecure.MD5.hash(data: Data(file.utf8)).map { String(format: "%02x", $0) }.joined()
            return URL(string: "https://upload.wikimedia.org/wikipedia/commons/transcoded/\(hash.prefix(1))/\(hash.prefix(2))/\(file)/\(file).mp3")
        case .youdao:
            return URL(string: "https://dict.youdao.com/dictvoice?audio=\(name)&type=\(american ? 2 : 1)")
        case .google:
            return URL(string: "https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=\(accent.language)&q=\(name)")
        case .system:
            return nil
        }
    }
}

@MainActor
final class Speaker {
    enum Outcome { case online, system, cancelled }
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var task: Task<Outcome, Never>?
    // Recordings stay in memory only. The time limit keeps a slow network from delaying the word.
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 1.5
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    // Words in other scripts are read by the matching macOS voice.
    nonisolated static func language(of word: String, accent: Accent) -> String {
        let scalars = word.unicodeScalars.map(\.value)
        if scalars.contains(where: { (0x3040...0x30FF).contains($0) }) { return "ja-JP" }
        if scalars.contains(where: { (0xAC00...0xD7AF).contains($0) }) { return "ko-KR" }
        if scalars.contains(where: { (0x0400...0x04FF).contains($0) }) { return "ru-RU" }
        if word.unicodeScalars.contains(where: \.properties.isIdeographic) { return "zh-CN" }
        return accent.language
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    @discardableResult
    func speak(_ word: String, source: VoiceSource, accent: Accent) -> Task<Outcome, Never> {
        stop()
        let task = Task { () -> Outcome in
            if let url = source.url(for: word, accent: accent) {
                let reply = try? await session.data(from: url)
                guard !Task.isCancelled else { return .cancelled }
                if let (data, response) = reply, (response as? HTTPURLResponse)?.statusCode == 200,
                   let player = try? AVAudioPlayer(data: data), player.play() {
                    self.player = player
                    return .online
                }
            }
            guard !Task.isCancelled else { return .cancelled }
            let utterance = AVSpeechUtterance(string: word)
            utterance.voice = Self.voice(for: Self.language(of: word, accent: accent))
            synthesizer.speak(utterance)
            return .system
        }
        self.task = task
        return task
    }

    // Prefers an enhanced or premium voice if one has been downloaded in System Settings.
    private static func voice(for language: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language && $0.quality != .default && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }
}
