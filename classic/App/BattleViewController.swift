import UIKit

/// 战斗里的一个单位：精灵逐帧播放 + 一次性动作 + 倒地/复活动画
final class FighterView: UIImageView {

    private let model: SpriteModel
    private var cache: [Int: UIImage] = [:]
    private var anim: SpriteModel.Anim?
    private var animPos = 0
    private var tick = 0
    private var timer: Timer?
    private var onceDone: (() -> Void)?

    /// 脚底在父视图中的位置
    var feet: CGPoint = .zero { didSet { layoutSelf() } }

    var idleAnim: Int = 0
    var attackAnim: Int = 0
    var deathAnim: Int = 0

    /// 每帧的秒数（原版按 MIDP 帧计时，tick = 60ms）
    static let frameSeconds: Double = 0.06

    init(spriteID: String) {
        let m = SpriteModel.load(id: spriteID) ?? SpriteModel.load(id: "100")!
        self.model = m
        super.init(frame: .zero)
        contentMode = .center
        isUserInteractionEnabled = false
        pickAnims()
        play(idleAnim)
        startTimer()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { timer?.invalidate() }

    /// 动作表：帧数最多的当攻击，帧数最少的当倒地
    private func pickAnims() {
        let ids = model.animIDs
        guard !ids.isEmpty else { return }
        idleAnim = ids.contains(0) ? 0 : ids[0]
        var best = ids[0], worst = ids[0]
        var bestN = 0, worstN = Int.max
        for id in ids {
            guard let a = model.anim(id: id) else { continue }
            let n = a.frameIds.count
            if n > bestN { bestN = n; best = id }
            if n < worstN { worstN = n; worst = id }
        }
        attackAnim = best
        deathAnim = worst
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: FighterView.frameSeconds, repeats: true) { [weak self] _ in
            self?.advance()
        }
    }

    func play(_ animID: Int, loop: Bool = true) {
        guard let a = model.anim(id: animID), !a.frameIds.isEmpty else { return }
        anim = a
        animPos = 0
        tick = 0
        onceDone = loop ? nil : onceDone
        apply()
    }

    /// 播一遍就回调（攻击、倒地都用它）
    func playOnce(_ animID: Int, then: (() -> Void)? = nil) {
        guard let a = model.anim(id: animID), !a.frameIds.isEmpty else { then?(); return }
        anim = a
        animPos = 0
        tick = 0
        onceDone = then
        apply()
        if a.frameIds.count == 1 {
            // 单帧动作不会自己走完，直接回调
            timer?.fire()
        }
    }

    private func advance() {
        guard let a = anim, !a.frameIds.isEmpty else { return }
        tick += 1
        let hold = max(1, a.durations[min(animPos, a.durations.count - 1)]) * 2
        if tick >= hold {
            tick = 0
            if animPos + 1 < a.frameIds.count {
                animPos += 1
                apply()
            } else if let done = onceDone {
                onceDone = nil
                done()
            } else {
                animPos = 0
                apply()
            }
        }
    }

    private func apply() {
        guard let a = anim, animPos < a.frameIds.count else { return }
        let idx = a.frameIds[animPos]
        if cache[idx] == nil, let r = model.render(frame: idx) { cache[idx] = r.image }
        if let img = cache[idx] { image = img }
        layoutSelf()
    }

    private func layoutSelf() {
        guard let img = image else { return }
        bounds = CGRect(origin: .zero, size: img.size)
        center = CGPoint(x: feet.x, y: feet.y - img.size.height / 2)
    }

    /// 倒地：播倒地动作 → 停 34 帧 → 14 帧淡入
    func fallThenRevive(completion: (() -> Void)? = nil) {
        playOnce(deathAnim) { [weak self] in
            guard let self = self else { return }
            // 倒地动作播完停在最后一帧，压 34 帧
            DispatchQueue.main.asyncAfter(deadline: .now() + FighterView.frameSeconds * 34) {
                self.alpha = 0
                UIView.animate(withDuration: FighterView.frameSeconds * 14,
                               delay: 0,
                               options: [.curveLinear]) {
                    self.alpha = 1
                } completion: { _ in
                    self.play(self.idleAnim)
                    completion?()
                }
            }
        }
    }

    /// 敌人倒下：播倒地动作 → 淡出
    func die(completion: (() -> Void)? = nil) {
        playOnce(deathAnim) { [weak self] in
            UIView.animate(withDuration: FighterView.frameSeconds * 14, animations: {
                self?.alpha = 0
            }, completion: { _ in completion?() })
        }
    }

    /// 受击闪红
    func flashHit() {
        let v = UIView(frame: bounds)
        v.backgroundColor = UIColor(red: 1, green: 0.2, blue: 0.2, alpha: 0.35)
        v.isUserInteractionEnabled = false
        addSubview(v)
        UIView.animate(withDuration: 0.16, animations: { v.alpha = 0 }) { _ in v.removeFromSuperview() }
    }

    /// 冲刺一步再回来
    func lunge(dx: CGFloat, completion: (() -> Void)? = nil) {
        let home = center
        UIView.animate(withDuration: 0.14, animations: { self.center = CGPoint(x: home.x + dx, y: home.y) }) { _ in
            UIView.animate(withDuration: 0.2, animations: { self.center = home }) { _ in completion?() }
        }
    }
}

/// 战斗界面：回合制，攻击/防御/逃跑，倒地带复活过渡
final class BattleViewController: UIViewController {

    private let heroSprite: String
    private let enemySprite: String
    private let placeName: String

    /// 打完/逃跑的回调（true = 胜利）
    var onFinish: ((Bool) -> Void)?

    private let hero = PlayerModel.shared
    private var heroHP = 1860
    private var heroHPMax = 1860
    private var enemyHP = 420
    private var enemyHPMax = 420

    private let backdrop = UIView()
    private let ground = UIView()
    private var heroFighter: FighterView!
    private var enemyFighter: FighterView!
    private let heroNameLabel = UILabel()
    private let enemyNameLabel = UILabel()
    private let logLabel = UILabel()
    private let buttons = UIStackView()
    private var busy = false

    init(heroSprite: String, enemySprite: String, place: String) {
        self.heroSprite = heroSprite
        self.enemySprite = enemySprite
        self.placeName = place
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1)

        backdrop.backgroundColor = UIColor(red: 0.09, green: 0.11, blue: 0.10, alpha: 1)
        view.addSubview(backdrop)

        ground.backgroundColor = UIColor(red: 0.13, green: 0.17, blue: 0.12, alpha: 1)
        view.addSubview(ground)

        heroFighter = FighterView(spriteID: heroSprite)
        heroFighter.transform = .identity
        view.addSubview(heroFighter)

        enemyFighter = FighterView(spriteID: enemySprite)
        enemyFighter.transform = CGAffineTransform(scaleX: -1, y: 1)
        view.addSubview(enemyFighter)

        for l in [heroNameLabel, enemyNameLabel] {
            l.font = .systemFont(ofSize: 11, weight: .medium)
            l.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
            l.numberOfLines = 2
            l.textAlignment = .center
            view.addSubview(l)
        }

        logLabel.font = .systemFont(ofSize: 12)
        logLabel.textColor = UIColor(white: 0.92, alpha: 1)
        logLabel.numberOfLines = 2
        logLabel.textAlignment = .center
        view.addSubview(logLabel)

        buttons.axis = .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 6
        let acts: [(String, Selector)] = [("攻击", #selector(doAttack)), ("防御", #selector(doGuard)), ("逃跑", #selector(flee))]
        for (t, a) in acts {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            b.setTitleColor(UIColor(red: 0.95, green: 0.86, blue: 0.62, alpha: 1), for: .normal)
            b.backgroundColor = UIColor(red: 0.16, green: 0.13, blue: 0.09, alpha: 0.95)
            b.layer.cornerRadius = 5
            b.layer.borderWidth = 1
            b.layer.borderColor = UIColor(red: 0.55, green: 0.44, blue: 0.24, alpha: 0.8).cgColor
            b.addTarget(self, action: a, for: .touchUpInside)
            buttons.addArrangedSubview(b)
        }
        view.addSubview(buttons)

        heroNameLabel.text = "\(hero.name)  Lv\(hero.level)\n\(heroHP)/\(heroHPMax)"
        enemyNameLabel.text = "\(placeName)\n\(enemyHP)/\(enemyHPMax)"
        logLabel.text = "遭遇战斗"
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let top = view.safeAreaInsets.top, bottom = view.safeAreaInsets.bottom
        backdrop.frame = CGRect(x: 0, y: 0, width: w, height: h * 0.78)
        ground.frame = CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.24)
        heroNameLabel.frame = CGRect(x: 8, y: top + 8, width: w / 2 - 12, height: 34)
        enemyNameLabel.frame = CGRect(x: w / 2 + 4, y: top + 8, width: w / 2 - 12, height: 34)
        logLabel.frame = CGRect(x: 16, y: h * 0.55, width: w - 32, height: 34)

        let scale = min(1.0, w / 320.0) * 1.0
        heroFighter.transform = CGAffineTransform(scaleX: scale, y: scale)
        enemyFighter.transform = CGAffineTransform(scaleX: -scale, y: scale)
        heroFighter.feet = CGPoint(x: w * 0.30, y: h * 0.72)
        enemyFighter.feet = CGPoint(x: w * 0.72, y: h * 0.72)

        let bh: CGFloat = 42
        buttons.frame = CGRect(x: 12, y: h - bottom - bh - 10, width: w - 24, height: bh)
    }

    // MARK: - 回合

    @objc private func doAttack() {
        guard !busy else { return }
        busy = true
        let dmg = Int.random(in: 52...96)
        logLabel.text = "\(hero.name) 攻击，造成 \(dmg) 伤害"
        heroFighter.playOnce(heroFighter.attackAnim) { [weak self] in
            self?.heroFighter.play(self?.heroFighter.idleAnim ?? 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.heroFighter.lunge(dx: 16)
            self.enemyFighter.flashHit()
            self.enemyHP = max(0, self.enemyHP - dmg)
            self.enemyNameLabel.text = "\(self.placeName)\n\(self.enemyHP)/\(self.enemyHPMax)"
            self.floatDamage(dmg, at: self.enemyFighter.center, color: UIColor(red: 1, green: 0.85, blue: 0.4, alpha: 1))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self = self else { return }
            if self.enemyHP <= 0 {
                self.enemyFighter.die {
                    self.logLabel.text = "战斗胜利"
                    self.showResult("战斗胜利")
                }
            } else {
                self.enemyTurn()
            }
        }
    }

    @objc private func doGuard() {
        guard !busy else { return }
        busy = true
        logLabel.text = "\(hero.name) 防御"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.enemyTurn(guarded: true)
        }
    }

    private func enemyTurn(guarded: Bool = false) {
        var dmg = Int.random(in: 24...48)
        if guarded { dmg /= 3 }
        enemyFighter.playOnce(enemyFighter.attackAnim) { [weak self] in
            self?.enemyFighter.play(self?.enemyFighter.idleAnim ?? 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.enemyFighter.lunge(dx: -16)
            self.heroFighter.flashHit()
            self.heroHP = max(0, self.heroHP - dmg)
            self.heroNameLabel.text = "\(self.hero.name)  Lv\(self.hero.level)\n\(self.heroHP)/\(self.heroHPMax)"
            self.floatDamage(dmg, at: self.heroFighter.center, color: UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1))
            self.logLabel.text = "受到 \(dmg) 伤害"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self else { return }
            if self.heroHP <= 0 {
                self.logLabel.text = "倒下了"
                self.heroFighter.fallThenRevive {
                    self.heroHP = self.heroHPMax
                    self.heroNameLabel.text = "\(self.hero.name)  Lv\(self.hero.level)\n\(self.heroHP)/\(self.heroHPMax)"
                    self.logLabel.text = "原地复活"
                    self.busy = false
                }
            } else {
                self.busy = false
            }
        }
    }

    @objc private func flee() {
        onFinish?(false)
        dismiss(animated: true)
    }

    private func floatDamage(_ v: Int, at p: CGPoint, color: UIColor) {
        let l = UILabel()
        l.text = "-\(v)"
        l.font = .systemFont(ofSize: 16, weight: .bold)
        l.textColor = color
        l.sizeToFit()
        l.center = CGPoint(x: p.x, y: p.y - 30)
        view.addSubview(l)
        UIView.animate(withDuration: 0.75, animations: {
            l.center = CGPoint(x: l.center.x, y: l.center.y - 34)
            l.alpha = 0
        }) { _ in l.removeFromSuperview() }
    }

    private func showResult(_ text: String) {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: 22, weight: .bold)
        l.textColor = UIColor(red: 0.96, green: 0.84, blue: 0.45, alpha: 1)
        l.sizeToFit()
        l.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY * 0.7)
        view.addSubview(l)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            self.onFinish?(true)
            self.dismiss(animated: true)
        }
    }

    override var prefersStatusBarHidden: Bool { true }
}
