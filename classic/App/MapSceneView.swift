import UIKit

/// 场景页：包住 MapSceneView，负责标题、地图切换和原声。
final class MapSceneViewController: UIViewController {

    private var mapID: String
    private var scene: MapSceneView!

    init(mapID: String) {
        self.mapID = mapID
        super.init(nibName: nil, bundle: nil)
        title = "\(MapRenderer.name(mapID: mapID)) \(mapID)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)
        buildScene()
        BGMPlayer.shared.play("main")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        scene?.syncHeroFashion()
    }

    private func buildScene() {
        scene?.removeFromSuperview()
        let s = MapSceneView(mapID: mapID)
        s.frame = view.bounds
        s.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        s.onSwitchMap = { [weak self] id in self?.show(mapID: id) }
        view.addSubview(s)
        scene = s
        title = "\(MapRenderer.name(mapID: mapID)) \(mapID)"
    }

    private func show(mapID id: String) {
        guard id != mapID else { return }
        mapID = id
        buildScene()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

/// 地图场景视图：按 maps305/<id>.json 的 tiles + layers/obj 记录，用 tiles/<id>.png 运行时合成。
/// 人物在等轴地图上按精灵动画行走，镜头跟随；背景乐用包内 assets/music 原曲。
final class MapSceneView: UIView {

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let hud = UILabel()
    private var character: CharacterView?
    private var monsters: [CharacterView] = []
    private var monsterKeys: [ObjectIdentifier: String] = [:]
    private var monsterInfo: [ObjectIdentifier: MonsterInfo] = [:]
    private var npcViews: [UIView] = []
    private var playersByView: [ObjectIdentifier: PlayerNpc] = [:]
    /// 当前地图地表主色，战斗界面沿用，打斗不跳色
    private var groundTint: UIColor?
    private let bar = UIStackView()
    private let bar2 = UIStackView()
    private let spriteBar = UIStackView()
    private var didFit = false
    private let mapID: String
    private let allMaps = MapRenderer.availableMapIDs()

    /// 切图回调（由控制器负责重建场景）
    var onSwitchMap: ((String) -> Void)?

    // MARK: - 交互

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        guard let hero = character, let img = imageView.image else { return }
        let p = g.location(in: imageView)
        // 先看有没有点到怪：点到就开打
        for m in monsters {
            let r = m.frame.insetBy(dx: -8, dy: -8)
            if r.contains(p) {
                fight(monster: m)
                return
            }
        }
        let clamped = CGPoint(x: min(max(p.x, 0), img.size.width - 1),
                              y: min(max(p.y, 0), img.size.height - 1))
        hero.walk(to: clamped)
        updateHUD()
    }

    /// 在地图上撒几只怪，位置和种类由地图号决定，切回同一张图还是那几只
    /// 取图片上某点的颜色（用于把地表色带进战斗）
    static func sample(_ img: UIImage, fx: CGFloat, fy: CGFloat) -> UIColor? {
        guard let cg = img.cgImage else { return nil }
        let w = cg.width, h = cg.height
        let x = min(max(0, Int(CGFloat(w) * fx)), w - 1)
        let y = min(max(0, Int(CGFloat(h) * fy)), h - 1)
        var px = [UInt8](repeating: 0, count: 4)
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: -CGFloat(x), y: -CGFloat(y), width: CGFloat(w), height: CGFloat(h)))
        return UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255,
                       blue: CGFloat(px[2]) / 255, alpha: 1)
    }

    private func spawnMonsters(on image: UIImage) {
        groundTint = MapSceneView.sample(image, fx: 0.5, fy: 0.9)
            ?? MapSceneView.sample(image, fx: 0.1, fy: 0.1)
        monsters.forEach { $0.removeFromSuperview() }
        monsters.removeAll()
        let ids = SpriteCatalog.ids
        guard !ids.isEmpty else { return }
        var seed = 7
        for ch in mapID.unicodeScalars { seed = (seed &* 31 &+ Int(ch.value)) & 0xFFFF }
        let w = image.size.width, h = image.size.height
        for i in 0..<3 {
            let key = "\(mapID)#\(i)"
            if PlayerModel.shared.defeated.contains(key) { continue }
            let pick = ids[(seed &+ i &* 977) % ids.count]
            let fx = w * (0.32 + CGFloat((seed &+ i &* 37) % 40) / 100)
            let fy = h * (0.38 + CGFloat((seed &+ i &* 53) % 26) / 100)
            // 优先用怪物表里的原版 icon1 当外观，包内没有这张精灵才退回随机
            let info = GameData.shared.monster(mapID: mapID, index: i, mapSeed: seed)
            var sprite = pick
            if let ic = info?.sprite, !ic.isEmpty, SpriteCatalog.ids.contains(ic) { sprite = ic }
            let m = CharacterView(spriteID: sprite, feet: CGPoint(x: fx, y: fy))
            imageView.addSubview(m)
            monsters.append(m)
            monsterKeys[ObjectIdentifier(m)] = key
            if let info = info {
                monsterInfo[ObjectIdentifier(m)] = info
            }
        }
    }

    /// 原版 NPC：坐标是 24px 格，名字挂在头顶，点名字出对话
    private func spawnNpcs(on image: UIImage) {
        npcViews.forEach { $0.removeFromSuperview() }
        npcViews.removeAll()
        for n in GameData.shared.npcs(mapID: mapID) {
            let px = CGFloat(n.x) * 24 + 12
            let py = CGFloat(n.y) * 24 + 20
            guard px >= 0, py >= 0, px <= image.size.width, py <= image.size.height else { continue }

            // 人（有精灵才画），不参与点击，免得挡走路
            if SpriteCatalog.ids.contains("\(n.icon)") {
                let body = CharacterView(spriteID: "\(n.icon)", feet: CGPoint(x: px, y: py))
                body.isUserInteractionEnabled = false
                body.alpha = 0.98
                imageView.addSubview(body)
                npcViews.append(body)
            }

            // 名字：原版是把名字做成小图（simple_<icon>.png），有就用原图，没有才用文字
            var nameView: UIView
            if let u = Bundle.main.url(forResource: "simple_\(n.icon)", withExtension: "png", subdirectory: "Assets/npclabel"),
               let img = UIImage(contentsOfFile: u.path) {
                let iv = UIImageView(image: img)
                let sc = min(2.0, 60.0 / max(1, img.size.width))
                let w = img.size.width * sc, h = img.size.height * sc
                iv.frame = CGRect(x: px - w / 2, y: py - 30 - h, width: w, height: h)
                iv.contentMode = .scaleAspectFit
                iv.isUserInteractionEnabled = true
                nameView = iv
            } else {
                let label = UILabel(frame: CGRect(x: px - 44, y: py - 34, width: 88, height: 13))
                label.text = n.name
                label.font = .systemFont(ofSize: 10, weight: .medium)
                label.textColor = UIColor(red: 1, green: 0.95, blue: 0.72, alpha: 1)
                label.textAlignment = .center
                label.backgroundColor = UIColor(white: 0, alpha: 0.28)
                label.layer.cornerRadius = 3
                label.clipsToBounds = true
                label.isUserInteractionEnabled = true
                nameView = label
            }
            nameView.accessibilityLabel = n.name
            nameView.accessibilityHint = n.talk
            nameView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapNpc(_:))))
            imageView.addSubview(nameView)
            npcViews.append(nameView)
        }
    }

    /// 在地图上摆几名“玩家”：数据来自包内 aiplayers/roster（2000 人，有职业/等级/阵营/性格/活跃时段）
    private func spawnPlayers(on image: UIImage) {
        playersByView.removeAll()
        let pool = GameData.shared.players
        guard !pool.isEmpty, !SpriteCatalog.ids.isEmpty else { return }
        let w = image.size.width, h = image.size.height
        let mid = Int(mapID) ?? 1
        let hour = Calendar.current.component(.hour, from: Date())
        // 同一张图固定挑 4 人；优先挑这个时段活跃、上线率高的
        let start = abs(mid &* 37) % max(1, pool.count)
        var picked: [PlayerNpc] = []
        var i = 0
        while picked.count < 4 && i < pool.count {
            let p = pool[(start + i) % pool.count]
            if p.hours.contains(hour) || p.rate >= 0.5 { picked.append(p) }
            i += 1
        }
        for (k, p) in picked.enumerated() {
            let fx = w * (0.18 + CGFloat((mid &+ k &* 23) % 58) / 100)
            let fy = h * (0.30 + CGFloat((mid &+ k &* 41) % 44) / 100)
            guard fx >= 0, fy >= 0, fx <= w, fy <= h else { continue }
            let sprite = SpriteCatalog.ids[abs(p.id) % SpriteCatalog.ids.count]
            let body = CharacterView(spriteID: sprite, feet: CGPoint(x: fx, y: fy))
            body.isUserInteractionEnabled = false
            imageView.addSubview(body)
            npcViews.append(body)

            let label = UILabel(frame: CGRect(x: fx - 56, y: fy - 40, width: 112, height: 24))
            label.numberOfLines = 2
            label.text = "\(p.name)\n\(p.camp)·\(p.level)级"
            label.font = .systemFont(ofSize: 9, weight: .medium)
            label.textColor = UIColor(red: 0.72, green: 0.93, blue: 1, alpha: 1)
            label.textAlignment = .center
            label.backgroundColor = UIColor(white: 0, alpha: 0.3)
            label.layer.cornerRadius = 3
            label.clipsToBounds = true
            label.isUserInteractionEnabled = true
            label.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapPlayer(_:))))
            imageView.addSubview(label)
            npcViews.append(label)
            playersByView[ObjectIdentifier(label)] = p
        }
    }

    @objc private func tapPlayer(_ g: UITapGestureRecognizer) {
        guard let v = g.view, let p = playersByView[ObjectIdentifier(v)] else { return }
        let a = UIAlertController(title: "\(p.name)  \(p.level)级 \(p.job)",
                                  message: "阵营：\(p.camp)\n性格：\(p.trait)\n（包内 aiplayers 名录里的玩家，当前为本地展示，未联网）",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "打个招呼", style: .default) { _ in
            let b = UIAlertController(title: nil, message: "\(p.name)：你好，今天也一起刷怪吧。", preferredStyle: .alert)
            b.addAction(UIAlertAction(title: "好", style: .default))
            self.window?.rootViewController?.present(b, animated: true)
        })
        a.addAction(UIAlertAction(title: "关闭", style: .cancel))
        window?.rootViewController?.present(a, animated: true)
    }

    @objc private func tapNpc(_ g: UITapGestureRecognizer) {
        guard let v = g.view, let name = v.accessibilityLabel else { return }
        let talk = v.accessibilityHint ?? ""
        let a = UIAlertController(title: name,
                                  message: talk.isEmpty ? "（他没有说话）" : talk,
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "好", style: .default))
        window?.rootViewController?.present(a, animated: true)
    }

    private func fight(monster: CharacterView) {
        guard let hero = character else { return }
        let vc = BattleViewController(heroSprite: hero.spriteID, enemySprite: monster.spriteID,
                                      monster: monsterInfo[ObjectIdentifier(monster)],
                                      tint: groundTint, scene: sceneSnapshot(),
                                      place: "\(MapRenderer.name(mapID: mapID))")
        let key = monsterKeys[ObjectIdentifier(monster)]
        vc.onFinish = { [weak self, weak monster] win in
            guard win, let m = monster else { return }
            if let k = key { PlayerModel.shared.markDefeated(k) }
            self?.monsters.removeAll { $0 === m }
            m.removeFromSuperview()
            self?.updateHUD()
        }
        window?.rootViewController?.present(vc, animated: true)
    }

    @objc private func prevSprite() { shiftSprite(-1) }
    @objc private func nextSprite() { shiftSprite(1) }

    private func shiftSprite(_ delta: Int) {
        guard let hero = character else { return }
        let ids = SpriteCatalog.ids
        guard !ids.isEmpty else { return }
        let cur = SpriteCatalog.index(of: hero.spriteID) ?? 0
        let next = (cur + delta + ids.count) % ids.count
        hero.setSprite(ids[next])
        updateHUD()
    }

    @objc private func cycleAnim() {
        character?.nextAnim()
        updateHUD()
    }

    @objc private func prevMap() { shiftMap(-1) }
    @objc private func nextMap() { shiftMap(1) }

    private func shiftMap(_ delta: Int) {
        guard !allMaps.isEmpty, let cur = allMaps.firstIndex(of: mapID) else { return }
        let next = (cur + delta + allMaps.count) % allMaps.count
        onSwitchMap?(allMaps[next])
    }

    @objc private func cycleMusic() {
        BGMPlayer.shared.next()
        updateHUD()
    }

    @objc private func openUI() {
        let vc = UIListViewController()
        vc.modalPresentationStyle = .fullScreen
        window?.rootViewController?.present(vc, animated: true)
    }

    @objc private func openMapList() {
        let nav = UINavigationController(rootViewController: MapListViewController())
        nav.modalPresentationStyle = .fullScreen
        window?.rootViewController?.present(nav, animated: true)
    }

    @objc private func startBattle() {
        guard let hero = character else { return }
        if let near = monsters.min(by: { a, b in
            hypot(a.feet.x - hero.feet.x, a.feet.y - hero.feet.y) <
            hypot(b.feet.x - hero.feet.x, b.feet.y - hero.feet.y)
        }) {
            fight(monster: near)
            return
        }
        let ids = SpriteCatalog.ids.filter { $0 != hero.spriteID }
        let enemy = ids.isEmpty ? "200" : ids[Int.random(in: 0..<ids.count)]
        let vc = BattleViewController(heroSprite: hero.spriteID, enemySprite: enemy,
                                      monster: nil, tint: groundTint, scene: sceneSnapshot(),
                                      place: MapRenderer.name(mapID: mapID))
        window?.rootViewController?.present(vc, animated: true)
    }

    /// 把当前镜头里看到的地图裁下来，给战斗界面当背景
    private func sceneSnapshot(width target: CGFloat = 480) -> UIImage? {
        guard let img = imageView.image, let cg = img.cgImage else { return nil }
        let z = max(scrollView.zoomScale, 0.01)
        var vis = CGRect(x: scrollView.contentOffset.x / z, y: scrollView.contentOffset.y / z,
                         width: scrollView.bounds.width / z, height: scrollView.bounds.height / z)
        vis = vis.intersection(CGRect(origin: .zero, size: img.size))
        guard vis.width > 8, vis.height > 8 else { return nil }
        let sx = CGFloat(cg.width) / max(1, img.size.width)
        let sy = CGFloat(cg.height) / max(1, img.size.height)
        let crop = CGRect(x: vis.minX * sx, y: vis.minY * sy,
                          width: vis.width * sx, height: vis.height * sy).integral
        guard crop.width >= 4, crop.height >= 4,
              let part = cg.cropping(to: crop) else { return nil }
        let raw = UIImage(cgImage: part)
        let w = min(target, max(160, raw.size.width))
        let h = w * raw.size.height / max(1, raw.size.width)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { _ in
            raw.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    /// 背包/装备面板关闭后，按当前时装刷新主角精灵
    func syncHeroFashion() {
        let want = PlayerModel.shared.fashionSpriteID ?? "100"
        if let hero = character, hero.spriteID != want { hero.setSprite(want) }
    }

    private func updateHUD() {
        guard let hero = character else { return }
        let anims = hero.availableAnimIDs.map(String.init).joined(separator: "/")
        hud.text = "  地图 \(mapID) · 人物 \(hero.spriteID) · 动作 \(hero.currentAnimID) [\(anims)] · 音乐 \(BGMPlayer.shared.trackName)\n  共 \(SpriteCatalog.ids.count) 个精灵 / \(allMaps.count) 张地图"
    }

    // MARK: - 镜头

    private func followHero(animated: Bool = false) {
        guard let hero = character, let img = imageView.image else { return }
        let z = max(scrollView.zoomScale, 0.01)
        let vis = CGSize(width: scrollView.bounds.width / z, height: scrollView.bounds.height / z)
        guard vis.width > 4, vis.height > 4 else { return }
        var cx = hero.feet.x, cy = hero.feet.y - 12
        cx = min(max(cx, vis.width / 2), max(vis.width / 2, img.size.width - vis.width / 2))
        cy = min(max(cy, vis.height / 2), max(vis.height / 2, img.size.height - vis.height / 2))
        let rect = CGRect(x: cx - vis.width / 2, y: cy - vis.height / 2,
                          width: vis.width, height: vis.height)
        scrollView.scrollRectToVisible(rect, animated: animated)
    }

    // MARK: - 构建

    init(mapID: String) {
        self.mapID = mapID
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)

        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.maximumZoomScale = 3.0
        scrollView.minimumZoomScale = 0.3
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.decelerationRate = .fast
        scrollView.delegate = self
        addSubview(scrollView)

        imageView.contentMode = .scaleAspectFit
        scrollView.addSubview(imageView)

        hud.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        hud.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        hud.numberOfLines = 2
        hud.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.85)
        addSubview(hud)

        if let img = MapRenderer.render(mapID: mapID) {
            imageView.image = img
            imageView.frame = CGRect(origin: .zero, size: img.size)
            imageView.isUserInteractionEnabled = true
            scrollView.contentSize = img.size

            let feet = CGPoint(x: img.size.width / 2, y: img.size.height / 2)
            let startSprite = PlayerModel.shared.fashionSpriteID ?? "100"
            let hero = CharacterView(spriteID: startSprite, feet: feet)
            hero.onStep = { [weak self] _ in self?.followHero() }
            imageView.addSubview(hero)
            character = hero

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            scrollView.addGestureRecognizer(tap)

            let info = MapRenderer.info(mapID: mapID)
            hud.text = "  \(MapRenderer.name(mapID: mapID)) · 地图 \(mapID) · \(Int(img.size.width))×\(Int(img.size.height)) · \(info.objects) 物件"
            buildBars()
            spawnMonsters(on: img)
            spawnNpcs(on: img)
            spawnPlayers(on: img)
            updateHUD()
        } else {
            hud.text = "  地图资源缺失"
        }
    }

    private func buildBars() {
        // 底排：原版功能面板（编号来自 assets/ui，已按标题文字核对）
        let panels: [(String, Int)] = [("背包", 2), ("角色", 3), ("技能", 32), ("宠物", 52), ("设置", 88)]
        bar.axis = .horizontal
        bar.distribution = .fillEqually
        bar.spacing = 6
        bar.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.94)
        for (t, id) in panels {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.tag = id
            b.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            b.setTitleColor(UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1), for: .normal)
            b.addTarget(self, action: #selector(openPanel(_:)), for: .touchUpInside)
            bar.addArrangedSubview(b)
        }
        style(bar2, titles: ["上张图", "音乐", "下张图", "战斗", "界面"],
              actions: [#selector(prevMap), #selector(cycleMusic), #selector(nextMap),
                        #selector(startBattle), #selector(openUI)])
        addSubview(bar2)
        addSubview(bar)

        // 右上竖排：调试用的换人/动作
        spriteBar.axis = .vertical
        spriteBar.distribution = .fillEqually
        spriteBar.spacing = 4
        let sprites: [(String, Selector)] = [("地图", #selector(openMapList)),
                                            ("动作", #selector(cycleAnim)),
                                            ("换人 ▶", #selector(nextSprite))]
        for (t, act) in sprites {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 11, weight: .medium)
            b.setTitleColor(.white, for: .normal)
            b.backgroundColor = UIColor(red: 0.16, green: 0.13, blue: 0.09, alpha: 0.90)
            b.layer.cornerRadius = 4
            b.addTarget(self, action: act, for: .touchUpInside)
            spriteBar.addArrangedSubview(b)
        }
        addSubview(spriteBar)
    }

    @objc private func openPanel(_ sender: UIButton) {
        let vc = UIListViewController(startID: sender.tag)
        vc.modalPresentationStyle = .fullScreen
        window?.rootViewController?.present(vc, animated: true)
    }

    private func style(_ stack: UIStackView, titles: [String], actions: [Selector]) {
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 8
        stack.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.92)
        for (i, t) in titles.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            b.setTitleColor(UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1), for: .normal)
            b.addTarget(self, action: actions[i], for: .touchUpInside)
            stack.addArrangedSubview(b)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        hud.frame = CGRect(x: 0, y: safeAreaInsets.top, width: bounds.width, height: 32)
        let barH: CGFloat = 40
        let bottom = bounds.height - safeAreaInsets.bottom
        bar.frame = CGRect(x: 0, y: bottom - barH, width: bounds.width, height: barH)
        bar2.frame = CGRect(x: 0, y: bottom - barH * 2 - 4, width: bounds.width, height: barH)
        spriteBar.frame = CGRect(x: bounds.width - 76, y: safeAreaInsets.top + 36, width: 68, height: 84)
        guard let img = imageView.image, bounds.width > 0 else { return }
        scrollView.contentInset = UIEdgeInsets(top: safeAreaInsets.top + 32,
                                              left: 0,
                                              bottom: safeAreaInsets.bottom + barH * 2 + 8,
                                              right: 0)
        guard !didFit else { return }
        didFit = true
        let availableHeight = max(120, bounds.height - safeAreaInsets.top - 32 - safeAreaInsets.bottom - barH * 2 - 8)
        let fitWidth = bounds.width / img.size.width
        let fitHeight = availableHeight / img.size.height
        let fit = min(max(max(fitWidth, fitHeight), 0.3), 2.0)
        scrollView.minimumZoomScale = fit * 0.5
        scrollView.maximumZoomScale = 3.0
        scrollView.zoomScale = fit
        followHero()
    }
}

extension MapSceneView: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
}

enum MapRenderer {

    struct Info {
        var size: CGSize = .zero
        var objects: Int = 0
        var tiles: Int = 0
    }

    private static var dir: URL? {
        Bundle.main.url(forResource: "maps", withExtension: nil, subdirectory: "Assets")
    }

    static func availableMapIDs() -> [String] {
        guard let dir = dir,
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return files
            .filter { $0.hasSuffix(".json") }
            .map { ($0 as NSString).deletingPathExtension }
            .sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    private static func load(mapID: String) -> [String: Any]? {
        guard let dir = dir else { return nil }
        let url = dir.appendingPathComponent("\(mapID).json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static var nameCache: [String: String]?
    private static var nameToFileCache: [String: String]?

    private static func normalizedName(_ raw: String) -> String {
        var s = raw.replacingOccurrences(of: #"[（(].*?[)）]"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"LV\d+"#, with: "", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func loadNameMap() -> [String: String] {
        if let cached = nameCache { return cached }
        var t: [String: String] = [:]
        if let u = Bundle.main.url(forResource: "gamedata", withExtension: nil, subdirectory: "Assets")?
            .appendingPathComponent("mapnames.json"),
           let d = try? Data(contentsOf: u),
           let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            for (k, v) in o { if let s = v as? String { t[k] = s } }
        }
        nameCache = t
        return t
    }

    /// 世界地图条目名对齐到本地地图文件 ID；名字能对上时，不用世界条目里的旧场景号硬找地图。
    static func fileID(worldEntry entry: WorldEntry) -> String? {
        let mapNames = loadNameMap()
        if nameToFileCache == nil {
            var reverse: [String: String] = [:]
            for (fileID, name) in mapNames {
                reverse[normalizedName(name)] = fileID
            }
            nameToFileCache = reverse
        }
        let key = normalizedName(entry.name)
        if let fileID = nameToFileCache?[key] { return fileID }
        return String(entry.id)
    }

    /// 地图名（优先本地 mapnames；本地缺号时用世界地图条目名兜底）
    static func name(mapID: String) -> String {
        let mapNames = loadNameMap()
        if let s = mapNames[mapID], !s.isEmpty { return s }
        for area in GameData.shared.worldAreas {
            for entry in area.entries {
                let fileID = fileID(worldEntry: entry)
                if fileID == mapID || String(entry.id) == mapID {
                    return entry.name
                }
            }
        }
        return "野外"
    }

    static func info(mapID: String) -> Info {
        var out = Info()
        guard let root = load(mapID: mapID) else { return out }
        out.size = CGSize(width: (root["mW"] as? Int) ?? 720, height: (root["mH"] as? Int) ?? 960)
        out.tiles = (root["tiles"] as? [[Any]])?.count ?? 0
        if let layers = root["layers"] as? [[String: Any]] {
            for l in layers { out.objects += (l["obj"] as? [[Any]])?.count ?? 0 }
        }
        return out
    }

    static func render(mapID: String) -> UIImage? {
        guard let root = load(mapID: mapID) else { return nil }

        let mW = (root["mW"] as? Int) ?? 720
        let mH = (root["mH"] as? Int) ?? 960
        let size = CGSize(width: mW, height: mH)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        var cache: [String: UIImage] = [:]
        var drawn = 0

        func tile(_ raw: String) -> UIImage? {
            let key = raw.split(separator: "_").first.map(String.init) ?? raw
            if let c = cache[key] { return c }
            guard let u = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "Assets/tiles"),
                  let img = UIImage(contentsOfFile: u.path) else { return nil }
            cache[key] = img
            return img
        }

        let image = renderer.image { ctx in
            UIColor(red: 0.11, green: 0.10, blue: 0.07, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext

            // 地表底色：用这张地图自己的调色板（mappalettes）铺一层柔和起伏的地毯
            cg.interpolationQuality = .high
            if let ground = groundImage(mapID: mapID, size: size) {
                ground.draw(in: CGRect(origin: .zero, size: size))
            } else {
                let b = groundBase(mapID: mapID)
                UIColor(red: CGFloat(b.0) / 255, green: CGFloat(b.1) / 255,
                        blue: CGFloat(b.2) / 255, alpha: 1).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
            }

            // 地面/地表补丁（maps305 的 tiles 表：[资源id, 变体, 列, 行]）
            if let tiles = root["tiles"] as? [[Any]] {
                for t in tiles where t.count >= 4 {
                    guard let img = tile(String(describing: t[0])),
                          let col = num(t[2]), let row = num(t[3]) else { continue }
                    let rect = CGRect(x: col * 24, y: row * 24, width: img.size.width, height: img.size.height)
                    img.draw(in: rect)
                    drawn += 1
                }
            }

            if let layers = root["layers"] as? [[String: Any]] {
                for layer in layers {
                    guard let objs = layer["obj"] as? [[Any]] else { continue }
                    for o in objs {
                        guard o.count >= 6 else { continue }
                        let id = String(describing: o[1])
                        guard let x = num(o[2]), let y = num(o[3]),
                              let w = num(o[4]), let h = num(o[5]) else { continue }
                        guard let img = tile(id) else { continue }
                        let flip = o.count > 6 ? (num(o[6]) ?? 0) : 0
                        let rect = CGRect(x: x, y: y, width: w, height: h)
                        if flip == 2 {
                            cg.saveGState()
                            cg.translateBy(x: rect.minX + rect.width, y: rect.minY)
                            cg.scaleBy(x: -1, y: 1)
                            img.draw(in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
                            cg.restoreGState()
                        } else {
                            img.draw(in: rect)
                        }
                        drawn += 1
                    }
                }
            }
        }
        print("map \(mapID): \(drawn) draws, \(cache.count) tiles")
        return image
    }

    private static var paletteCache: [String: (Double, Double, Double)] = [:]

    /// 地毯底色：从 mappalettes/<地图>_<n>.bin 取 3 字节一组的调色板，用中位色作基调
    static func groundBase(mapID: String) -> (Double, Double, Double) {
        if let c = paletteCache[mapID] { return c }
        var base: (Double, Double, Double) = (66, 70, 50)
        if let dir = Bundle.main.url(forResource: "palettes", withExtension: nil, subdirectory: "Assets"),
           let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) {
            let cand = files.filter { $0.hasPrefix(mapID + "_") && $0.hasSuffix(".bin") }.sorted()
            if let f = cand.first, let d = try? Data(contentsOf: dir.appendingPathComponent(f)) {
                let b = [UInt8](d)
                var cols: [(Int, Int, Int)] = []
                var i = 0
                while i + 3 <= b.count {
                    cols.append((Int(b[i]), Int(b[i + 1]), Int(b[i + 2])))
                    i += 3
                }
                if !cols.isEmpty {
                    cols.sort { ($0.0 + $0.1 + $0.2) < ($1.0 + $1.1 + $1.2) }
                    let m = cols[cols.count / 2]
                    base = (Double(m.0), Double(m.1), Double(m.2))
                }
            }
        }
        paletteCache[mapID] = base
        return base
    }

    private static func hash2(_ x: Int, _ y: Int, _ seed: UInt64) -> Double {
        var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263)) &+ seed &* 1442695040888963407
        h ^= h >> 13
        h = h &* 1274126177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65535.0
    }

    private static func vnoise(_ x: Double, _ y: Double, cell: Double, seed: UInt64) -> Double {
        let gx = x / cell, gy = y / cell
        let x0 = Int(floor(gx)), y0 = Int(floor(gy))
        let tx = gx - Double(x0), ty = gy - Double(y0)
        let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
        let a = hash2(x0, y0, seed), b = hash2(x0 + 1, y0, seed)
        let c = hash2(x0, y0 + 1, seed), d = hash2(x0 + 1, y0 + 1, seed)
        let top = a + (b - a) * sx
        let bot = c + (d - c) * sx
        return top + (bot - top) * sy
    }

    /// 生成一块地毯：调色板中位色 + 三层噪声起伏（低分辨率生成后放大，边缘柔和不规则）
    static func groundImage(mapID: String, size: CGSize) -> UIImage? {
        let base = groundBase(mapID: mapID)
        let step = 3.0
        let w = max(1, Int(size.width / step)), h = max(1, Int(size.height / step))
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        func clamp(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v))) }
        for y in 0..<h {
            let py = Double(y) * step
            for x in 0..<w {
                let px = Double(x) * step
                let d1 = (vnoise(px, py, cell: 96, seed: 21) - 0.5) * 22
                let d2 = (vnoise(px, py, cell: 24, seed: 22) - 0.5) * 8
                let d3 = (vnoise(px, py, cell: 3, seed: 23) - 0.5) * 6
                let t = d1 + d2 + d3
                let o = (y * w + x) * 4
                bytes[o] = clamp(base.0 + t)
                bytes[o + 1] = clamp(base.1 + t * 0.95)
                bytes[o + 2] = clamp(base.2 + t * 0.85)
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: w * 4, space: cs,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true,
                               intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private static func num(_ v: Any) -> CGFloat? {
        if let i = v as? Int { return CGFloat(i) }
        if let d = v as? Double { return CGFloat(d) }
        if let s = v as? String { return CGFloat(Double(s) ?? 0) }
        return nil
    }
}





