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
    private let monster: MonsterInfo?
    private let tint: UIColor?
    private let scene: UIImage?

    /// 打完/逃跑的回调（true = 胜利）
    var onFinish: ((Bool) -> Void)?

    private let hero = PlayerModel.shared
    private var heroHP = 1860
    private var heroHPMax = 1860
    private var enemyHP = 420
    private var enemyHPMax = 420
    private var heroMP = 640
    private var heroMPMax = 640

    private let backdrop = UIImageView()
    private let ground = UIImageView()
    private var heroFighter: FighterView!
    private var enemyFighter: FighterView!
    private var petFighter: FighterView?
    private var petNameLabel: UILabel?
    private let heroNameLabel = UILabel()
    private let heroBar = UIView()
    private let enemyBar = UIView()
    private let enemyNameLabel = UILabel()
    private let logLabel = UILabel()
    private let buttons = UIStackView()
    private var busy = false

    init(heroSprite: String, enemySprite: String, monster: MonsterInfo?, tint: UIColor?, scene: UIImage? = nil, place: String) {
        self.heroSprite = heroSprite
        self.enemySprite = enemySprite
        self.monster = monster
        self.tint = tint
        self.scene = scene
        self.placeName = place
        super.init(nibName: nil, bundle: nil)
        if let mo = monster {
            enemyHP = mo.hp
            enemyHPMax = mo.hp
        }
        let m = PlayerModel.shared
        heroHP = m.hp
        heroHPMax = m.hpMax
        heroMP = m.mp
        heroMPMax = m.mpMax
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1)

        backdrop.contentMode = .scaleAspectFill
        backdrop.clipsToBounds = true
        if let sc = scene {
            backdrop.image = sc
            backdrop.alpha = 0.62
        } else {
            backdrop.backgroundColor = (tint ?? UIColor(red: 0.09, green: 0.11, blue: 0.10, alpha: 1))
                .blend(with: UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1), ratio: 0.55)
        }
        view.addSubview(backdrop)

        ground.contentMode = .scaleAspectFill
        ground.clipsToBounds = true
        if let sc = scene {
            ground.image = sc
            ground.alpha = 0.85
            let shade = UIView()
            shade.tag = 991
            shade.backgroundColor = UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 0.30)
            shade.isUserInteractionEnabled = false
            ground.addSubview(shade)
            shade.frame = ground.bounds
            shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        } else {
            ground.backgroundColor = (tint ?? UIColor(red: 0.13, green: 0.17, blue: 0.12, alpha: 1))
                .blend(with: UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1), ratio: 0.3)
        }
        view.addSubview(ground)

        heroFighter = FighterView(spriteID: heroSprite)
        heroFighter.transform = .identity
        view.addSubview(heroFighter)

        enemyFighter = FighterView(spriteID: enemySprite)
        enemyFighter.transform = CGAffineTransform(scaleX: -1, y: 1)
        view.addSubview(enemyFighter)

        // 出战宠物：有对应精灵就站到人物身后
        if let pet = PlayerModel.shared.activePet, SpriteCatalog.ids.contains("\(pet.icon)") {
            let f = FighterView(spriteID: "\(pet.icon)")
            view.addSubview(f)
            petFighter = f
            let l = UILabel()
            l.font = .systemFont(ofSize: 10, weight: .medium)
            l.textColor = UIColor(red: 0.72, green: 0.90, blue: 0.72, alpha: 1)
            l.text = pet.name
            l.textAlignment = .center
            view.addSubview(l)
            petNameLabel = l
        }

        for l in [heroNameLabel, enemyNameLabel] {
            l.font = .systemFont(ofSize: 11, weight: .medium)
            l.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
            l.numberOfLines = 2
            l.textAlignment = .center
            view.addSubview(l)
        }

        for (bg, fg) in [(heroBar, 0), (enemyBar, 1)] {
            bg.backgroundColor = UIColor(white: 1, alpha: 0.12)
            bg.layer.cornerRadius = 2
            let fill = UIView()
            fill.tag = 100 + fg
            fill.backgroundColor = fg == 0 ? UIColor(red: 0.42, green: 0.82, blue: 0.45, alpha: 1)
                                          : UIColor(red: 0.85, green: 0.32, blue: 0.28, alpha: 1)
            bg.addSubview(fill)
            view.addSubview(bg)
        }

        logLabel.font = .systemFont(ofSize: 12)
        logLabel.textColor = UIColor(white: 0.92, alpha: 1)
        logLabel.numberOfLines = 2
        logLabel.textAlignment = .center
        view.addSubview(logLabel)

        buttons.axis = .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 6
        let acts: [(String, Selector)] = [("攻击", #selector(doAttack)), ("技能", #selector(openSkills)), ("防御", #selector(doGuard)), ("逃跑", #selector(flee))]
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

        refreshHeroLabel()
        enemyNameLabel.text = enemyText()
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
        heroBar.frame = CGRect(x: 10, y: top + 44, width: w / 2 - 20, height: 5)
        enemyBar.frame = CGRect(x: w / 2 + 10, y: top + 44, width: w / 2 - 20, height: 5)
        updateBars()

        let scale = min(1.0, w / 320.0) * 1.0
        heroFighter.transform = CGAffineTransform(scaleX: scale, y: scale)
        enemyFighter.transform = CGAffineTransform(scaleX: -scale, y: scale)
        heroFighter.feet = CGPoint(x: w * 0.30, y: h * 0.72)
        enemyFighter.feet = CGPoint(x: w * 0.72, y: h * 0.72)
        if let f = petFighter {
            f.transform = CGAffineTransform(scaleX: scale * 0.62, y: scale * 0.62)
            f.feet = CGPoint(x: w * 0.30 - 46 * scale, y: h * 0.745)
            petNameLabel?.frame = CGRect(x: f.center.x - 34, y: f.center.y - 12, width: 68, height: 12)
        }

        let bh: CGFloat = 42
        buttons.frame = CGRect(x: 12, y: h - bottom - bh - 10, width: w - 24, height: bh)
    }

    // MARK: - 状态

    private func enemyText() -> String {
        let nm = monster.map { "\($0.name) Lv\($0.level)" } ?? placeName
        return "\(nm)\n\(BattleViewController.fmt(enemyHP))/\(BattleViewController.fmt(enemyHPMax))"
    }

    private static func fmt(_ v: Int) -> String {
        if v >= 100_000_000 { return String(format: "%.1f亿", Double(v) / 100_000_000) }
        if v >= 10_000 { return String(format: "%.1f万", Double(v) / 10_000) }
        return "\(v)"
    }

    /// 打怪伤害：按对方血量比例算，人物等级相对怪物等级越高越痛
    private func heroDamage() -> Int {
        let ml = max(1, monster?.level ?? hero.level)
        let ratio = min(2.2, max(0.35, Double(hero.level) / Double(ml)))
        var pct = Double.random(in: 0.12...0.26) * ratio
        // 身上装备战力加成：+100 战力约 +25% 伤害
        pct *= 1 + Double(PlayerModel.shared.equipmentPower) / 400
        return max(1, Int(Double(enemyHPMax) * pct))
    }

    /// 时装生命/法力吸收：命中后回 100 血、100 蓝（15209）
    private func applyAbsorb() {
        let absorb = PlayerModel.shared.fashionAbsorb
        guard absorb > 0 else { return }
        heroHP = min(heroHPMax, heroHP + absorb)
        heroMP = min(heroMPMax, heroMP + absorb)
        refreshHeroLabel()
        floatDamage(absorb, at: heroFighter.center,
                    color: UIColor(red: 0.55, green: 0.95, blue: 0.6, alpha: 1), prefix: "+")
    }

    private func enemyDamage(guarded: Bool) -> Int {
        let ml = max(1, monster?.level ?? hero.level)
        let ratio = min(1.8, max(0.4, Double(ml) / Double(max(1, hero.level))))
        var pct = Double.random(in: 0.05...0.12) * ratio
        if guarded { pct /= 3 }
        return max(1, Int(Double(heroHPMax) * pct))
    }

    private func refreshHeroLabel() {
        heroNameLabel.text = "\(hero.name)  Lv\(hero.level)\n\(BattleViewController.fmt(heroHP))/\(BattleViewController.fmt(heroHPMax))   MP \(heroMP)/\(heroMPMax)"
        updateBars()
    }

    private func updateBars() {
        if let f = heroBar.viewWithTag(100) {
            let r = heroHPMax > 0 ? CGFloat(heroHP) / CGFloat(heroHPMax) : 0
            f.frame = CGRect(x: 0, y: 0, width: heroBar.bounds.width * max(0, min(1, r)), height: heroBar.bounds.height)
        }
        if let f = enemyBar.viewWithTag(101) {
            let r = enemyHPMax > 0 ? CGFloat(enemyHP) / CGFloat(enemyHPMax) : 0
            f.frame = CGRect(x: 0, y: 0, width: enemyBar.bounds.width * max(0, min(1, r)), height: enemyBar.bounds.height)
        }
    }

    private func syncModel() {
        let p = PlayerModel.shared
        p.hp = heroHP
        p.hpMax = heroHPMax
        p.mp = heroMP
        p.mpMax = heroMPMax
    }

    private func mpCost(_ lv: Int) -> Int { 8 + lv * 3 }

    // MARK: - 技能

    @objc private func openSkills() {
        guard !busy else { return }
        let usable = hero.learned.filter { $0.0.type != 3 }
        guard !usable.isEmpty else {
            logLabel.text = "没有可用技能"
            return
        }
        let panel = UIView(frame: view.bounds)
        panel.backgroundColor = UIColor(white: 0, alpha: 0.55)
        let listH = min(view.bounds.height * 0.62, CGFloat(usable.count) * 44 + 60)
        let box = UIView(frame: CGRect(x: 20, y: (view.bounds.height - listH) / 2,
                                       width: view.bounds.width - 40, height: listH))
        box.backgroundColor = UIColor(red: 0.11, green: 0.09, blue: 0.07, alpha: 0.98)
        box.layer.cornerRadius = 6
        box.layer.borderWidth = 1
        box.layer.borderColor = UIColor(red: 0.55, green: 0.44, blue: 0.24, alpha: 0.9).cgColor

        let title = UILabel(frame: CGRect(x: 0, y: 8, width: box.bounds.width, height: 24))
        title.text = "选择技能"
        title.textAlignment = .center
        title.font = .systemFont(ofSize: 14, weight: .medium)
        title.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        box.addSubview(title)

        let sv = UIScrollView(frame: CGRect(x: 8, y: 36, width: box.bounds.width - 16, height: box.bounds.height - 46))
        sv.showsVerticalScrollIndicator = true
        for (i, item) in usable.enumerated() {
            let (sk, lv) = item
            let b = UIButton(type: .system)
            b.frame = CGRect(x: 0, y: CGFloat(i) * 44, width: sv.bounds.width, height: 42)
            b.contentHorizontalAlignment = .left
            b.setTitle("\(sk.name)   Lv\(lv)", for: .normal)
            b.setTitleColor(UIColor(red: 0.90, green: 0.88, blue: 0.82, alpha: 1), for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 13)
            b.tag = i
            b.addTarget(self, action: #selector(pickSkill(_:)), for: .touchUpInside)
            sv.addSubview(b)

            let c = UILabel(frame: CGRect(x: sv.bounds.width - 70, y: CGFloat(i) * 44 + 12, width: 66, height: 18))
            c.text = "MP \(mpCost(lv))"
            c.font = .systemFont(ofSize: 11)
            c.textColor = UIColor(red: 0.62, green: 0.78, blue: 0.95, alpha: 1)
            c.textAlignment = .right
            sv.addSubview(c)
        }
        sv.contentSize = CGSize(width: sv.bounds.width, height: CGFloat(usable.count) * 44)
        box.addSubview(sv)
        panel.addSubview(box)
        panel.tag = 9911
        let tap = UITapGestureRecognizer(target: self, action: #selector(closeSkillPanel))
        panel.addGestureRecognizer(tap)
        view.addSubview(panel)
    }

    @objc private func closeSkillPanel() {
        view.viewWithTag(9911)?.removeFromSuperview()
    }

    @objc private func pickSkill(_ sender: UIButton) {
        closeSkillPanel()
        let usable = hero.learned.filter { $0.0.type != 3 }
        guard sender.tag < usable.count else { return }
        let (sk, lv) = usable[sender.tag]
        cast(sk, lv)
    }

    private func cast(_ sk: SkillInfo, _ lv: Int) {
        guard !busy else { return }
        let cost = mpCost(lv)
        guard heroMP >= cost else {
            logLabel.text = "法力不足"
            return
        }
        busy = true
        heroMP -= cost
        refreshHeroLabel()

        if sk.type == 2 {
            let heal = 40 + lv * 8
            heroHP = min(heroHPMax, heroHP + heal)
            refreshHeroLabel()
            logLabel.text = "\(sk.name) Lv\(lv) 恢复 \(heal) 生命"
            playEffect(lv >= 5 ? .star : .magic, at: heroFighter.center, scale: 0.9)
            floatDamage(heal, at: heroFighter.center,
                        color: UIColor(red: 0.55, green: 0.95, blue: 0.6, alpha: 1), prefix: "+")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.enemyTurn() }
            return
        }

        let dmg = Int(Double(heroDamage()) * 1.35)
        logLabel.text = "\(sk.name) Lv\(lv) 造成 \(dmg) 伤害"
        heroFighter.playOnce(heroFighter.attackAnim) { [weak self] in
            self?.heroFighter.play(self?.heroFighter.idleAnim ?? 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.heroFighter.lunge(dx: 16)
            self.enemyFighter.flashHit()
            self.enemyHP = max(0, self.enemyHP - dmg)
            self.enemyNameLabel.text = self.enemyText()
            self.updateBars()
            self.floatDamage(dmg, at: self.enemyFighter.center,
                             color: UIColor(red: 1, green: 0.85, blue: 0.4, alpha: 1))
            self.playEffect(SkillEffect.kind(forSkill: sk.name), at: self.enemyFighter.center)
            self.applyAbsorb()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self = self else { return }
            if self.enemyHP <= 0 { self.win() } else { self.enemyTurn() }
        }
    }

    // MARK: - 特效

    /// 在某个位置放一张特效图：弹一下放大再淡出
    private func playEffect(_ kind: SkillEffect.Kind, at point: CGPoint, scale: CGFloat = 1.0) {
        guard let img = SkillEffect.shared.image(kind) else { return }
        let maxSide = min(view.bounds.width * 0.6, 220) * scale
        let ratio = img.size.height / max(1, img.size.width)
        var w = maxSide
        var h = maxSide * ratio
        if h > maxSide * 1.2 {
            h = maxSide * 1.2
            w = h / max(0.2, ratio)
        }
        let iv = UIImageView(image: img)
        iv.frame = CGRect(x: point.x - w * 0.42, y: point.y - h * 0.5, width: w * 0.84, height: h * 0.84)
        iv.contentMode = .scaleAspectFit
        iv.isUserInteractionEnabled = false
        iv.alpha = 0.0
        iv.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        view.addSubview(iv)

        UIView.animate(withDuration: 0.16, animations: {
            iv.alpha = 1
            iv.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
        }) { _ in
            UIView.animate(withDuration: 0.42, delay: 0.06, options: [.curveEaseOut], animations: {
                iv.alpha = 0
                iv.transform = CGAffineTransform(scaleX: 1.22, y: 1.22)
            }) { _ in
                iv.removeFromSuperview()
            }
        }
    }

    // MARK: - 结算

    private func win() {
        enemyFighter.die { [weak self] in
            guard let self = self else { return }
            self.syncModel()
            let gain = self.monster?.expReward ?? (Int.random(in: 60...140))
            let before = PlayerModel.shared.level
            self.settle(exp: gain)
            let up = PlayerModel.shared.level > before
            var dropLine = ""
            if let it = self.rollDrop() {
                PlayerModel.shared.addItem(it.id)
                dropLine = "  掉落 \(it.name)"
            }
            self.logLabel.text = "战斗胜利"
            self.showResult((up ? "升级！Lv\(PlayerModel.shared.level)" : "战斗胜利  经验 +\(gain)") + dropLine)
        }
    }

    /// 掉落：怪物等级越高，能掉的东西越好；小概率掉落电玩英雄时装
    private func rollDrop() -> ItemInfo? {
        let owned = Set(PlayerModel.shared.bag.map { $0.id })
        let roll = Double.random(in: 0...1)
        if roll < 0.03, !owned.contains(15209), let strong = GameData.shared.item(id: 15209) {
            return strong
        }
        if roll < 0.08, !owned.contains(15188), let base = GameData.shared.item(id: 15188) {
            return base
        }
        guard Double.random(in: 0...1) < 0.6 else { return nil }
        let lv = monster?.level ?? 1
        let cap = min(7, max(0, lv / 18))
        let pool = GameData.shared.items.filter { $0.grade <= cap && $0.type > 0 && !$0.name.isEmpty }
        guard !pool.isEmpty else { return nil }
        return pool.randomElement()
    }

    private func settle(exp gain: Int) {
        let p = PlayerModel.shared
        p.exp += gain
        p.coin += Int.random(in: 3...12)
        // 升级按原版经验表（1~97 级）走，技能点也按表给
        while p.exp >= p.expNext && p.level < 200 {
            p.exp -= p.expNext
            let up = p.level + 1
            p.level = up
            p.sp += GameData.shared.spOnUpgrade(to: up)
            p.expNext = GameData.shared.expNeed(level: up)
            p.hpMax += 120
            p.mpMax += 40
            p.hp = p.hpMax
            p.mp = p.mpMax
        }
        heroHPMax = p.hpMax
        heroMPMax = p.mpMax
        heroHP = p.hp
        heroMP = p.mp
        p.save()
        refreshHeroLabel()
    }

    // MARK: - 回合

    @objc private func doAttack() {
        guard !busy else { return }
        busy = true
        let dmg = heroDamage()
        logLabel.text = "\(hero.name) 攻击，造成 \(dmg) 伤害"
        heroFighter.playOnce(heroFighter.attackAnim) { [weak self] in
            self?.heroFighter.play(self?.heroFighter.idleAnim ?? 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.heroFighter.lunge(dx: 16)
            self.enemyFighter.flashHit()
            self.enemyHP = max(0, self.enemyHP - dmg)
            self.enemyNameLabel.text = self.enemyText()
            self.updateBars()
            self.floatDamage(dmg, at: self.enemyFighter.center, color: UIColor(red: 1, green: 0.85, blue: 0.4, alpha: 1))
            self.applyAbsorb()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) { [weak self] in
            guard let self = self, self.enemyHP > 0 else { return }
            self.petStrike()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self = self else { return }
            if self.enemyHP <= 0 {
                self.win()
            } else {
                self.enemyTurn()
            }
        }
    }

    /// 宠物补刀：一半几率跟着打一下
    private func petStrike() {
        guard let p = PlayerModel.shared.activePet, let f = petFighter else { return }
        guard Double.random(in: 0...1) < 0.5, enemyHP > 0 else { return }
        let lo = max(1, p.attackMin)
        let hi = max(lo + 1, p.attackMax)
        let raw = Int.random(in: lo...hi) / 10 + p.level * 2 + p.grow / 3
        let dmg = max(1, min(enemyHP, min(Int(Double(enemyHPMax) * 0.22), raw)))
        logLabel.text = "\(p.name) 助战，造成 \(dmg) 伤害"
        f.playOnce(f.attackAnim) { [weak self] in
            self?.petFighter?.play(self?.petFighter?.idleAnim ?? 0)
        }
        f.lunge(dx: 14)
        enemyFighter.flashHit()
        enemyHP = max(0, enemyHP - dmg)
        enemyNameLabel.text = enemyText()
        updateBars()
        floatDamage(dmg, at: enemyFighter.center, color: UIColor(red: 0.75, green: 0.95, blue: 0.6, alpha: 1))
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
        let dmg = enemyDamage(guarded: guarded)
        enemyFighter.playOnce(enemyFighter.attackAnim) { [weak self] in
            self?.enemyFighter.play(self?.enemyFighter.idleAnim ?? 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.enemyFighter.lunge(dx: -16)
            self.heroFighter.flashHit()
            self.heroHP = max(0, self.heroHP - dmg)
            self.refreshHeroLabel()
            self.floatDamage(dmg, at: self.heroFighter.center, color: UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1))
            self.logLabel.text = "受到 \(dmg) 伤害"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self else { return }
            if self.heroHP <= 0 {
                self.logLabel.text = "倒下了"
                self.heroFighter.fallThenRevive {
                    self.heroHP = self.heroHPMax
                    self.refreshHeroLabel()
                    self.logLabel.text = "原地复活"
                    self.busy = false
                }
            } else {
                self.busy = false
            }
        }
    }

    @objc private func flee() {
        syncModel()
        onFinish?(false)
        dismiss(animated: true)
    }

    private func floatDamage(_ v: Int, at p: CGPoint, color: UIColor, prefix: String = "-") {
        let l = UILabel()
        l.text = "\(prefix)\(v)"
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







extension UIColor {
    /// 与另一色混合，ratio 为另一色占比
    func blend(with other: UIColor, ratio: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = min(1, max(0, ratio))
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t,
                       blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}
