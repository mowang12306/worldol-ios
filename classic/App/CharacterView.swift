import UIKit

/// 地图上的人物：按 .spr 的动画表逐帧播放，点地图走过去。
final class CharacterView: UIImageView {

    private let model: SpriteModel
    private var cache: [Int: (UIImage, CGPoint)] = [:]
    private var anim: SpriteModel.Anim?
    private var animPos = 0
    private var tickInFrame = 0
    private var timer: Timer?

    /// 脚底在地图坐标系中的位置
    private(set) var feet: CGPoint
    private var target: CGPoint?

    private let tickSeconds = 0.06
    private let speed: CGFloat = 5.0      // 每 tick 移动的地图像素

    init(spriteID: String, feet: CGPoint) {
        model = SpriteModel.load(id: spriteID) ?? SpriteModel.load(id: "100")!
        self.feet = feet
        super.init(frame: .zero)
        contentMode = .center
        isUserInteractionEnabled = false
        play(animID: 0)
        startTimer()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { timer?.invalidate() }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: tickSeconds, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func walk(to point: CGPoint) {
        target = point
        play(animID: 2)
    }

    private func play(animID: Int) {
        guard let a = model.anim(id: animID), a.frameIds.count > 0 else { return }
        if anim?.id == a.id { return }
        anim = a
        animPos = 0
        tickInFrame = 0
        applyFrame()
    }

    private func tick() {
        if let t = target {
            let dx = t.x - feet.x, dy = t.y - feet.y
            let dist = sqrt(dx * dx + dy * dy)
            if dist <= speed {
                feet = t
                target = nil
                play(animID: 0)
            } else {
                feet = CGPoint(x: feet.x + dx / dist * speed, y: feet.y + dy / dist * speed)
                let mirrored = dx < 0
                if (transform.a < 0) != mirrored {
                    transform = mirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity
                }
            }
        }

        guard let a = anim, a.frameIds.count > 0 else { return }
        tickInFrame += 1
        if tickInFrame >= max(1, a.durations[min(animPos, a.durations.count - 1)]) * 2 {
            tickInFrame = 0
            animPos = (animPos + 1) % a.frameIds.count
            applyFrame()
        }
        layoutImage()
    }

    private func applyFrame() {
        guard let a = anim, animPos < a.frameIds.count else { return }
        let idx = a.frameIds[animPos]
        if cache[idx] == nil, let r = model.render(frame: idx) {
            cache[idx] = r
        }
        if let (img, _) = cache[idx] { image = img }
        layoutImage()
    }

    private func layoutImage() {
        guard let a = anim, animPos < a.frameIds.count,
              let (img, anchor) = cache[a.frameIds[animPos]] else { return }
        frame = CGRect(x: feet.x - anchor.x,
                       y: feet.y - anchor.y,
                       width: img.size.width,
                       height: img.size.height)
    }
}