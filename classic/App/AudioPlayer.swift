import AVFoundation

/// 包内 assets/music 里的 mp3 原声（main / city / wild / att 是长曲，其余是音效）
final class BGMPlayer {

    static let shared = BGMPlayer()

    /// 循环播放的长曲
    static let tracks: [String] = ["main", "city", "wild", "att"]

    private var player: AVAudioPlayer?
    private(set) var trackName: String = ""

    private init() {}

    func play(_ name: String) {
        if trackName == name, let p = player {
            if !p.isPlaying { p.play() }
            return
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "Assets/music"),
              let p = try? AVAudioPlayer(contentsOf: url) else {
            print("bgm missing: \(name)")
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("audio session: \(error)")
        }
        p.numberOfLoops = -1
        p.volume = 0.6
        p.prepareToPlay()
        p.play()
        player = p
        trackName = name
    }

    /// 切到下一首长曲，返回曲名
    @discardableResult
    func next() -> String {
        let all = BGMPlayer.tracks
        let cur = all.firstIndex(of: trackName) ?? -1
        let name = all[(cur + 1) % all.count]
        play(name)
        return name
    }

    /// 短音效（不打断背景乐）
    func sound(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "Assets/music"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.volume = 0.8
        p.play()
        effects.append(p)
        if effects.count > 4 { effects.removeFirst() }
    }

    private var effects: [AVAudioPlayer] = []
}