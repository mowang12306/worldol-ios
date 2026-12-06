import UIKit

/// 场景页：包住 MapSceneView，负责标题和缩放提示。
final class MapSceneViewController: UIViewController {

    private let mapID: String
    private var scene: MapSceneView!

    init(mapID: String) {
        self.mapID = mapID
        super.init(nibName: nil, bundle: nil)
        title = "地图 \(mapID)"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)
        scene = MapSceneView(mapID: mapID)
        scene.frame = view.bounds
        scene.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(scene)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

/// 地图场景视图：按 maps305/<id>.json 的 tiles + layers/obj 记录，用 tiles/<id>.png 运行时合成。
/// 数据与资源都来自古早版 APK，不是重绘。
final class MapSceneView: UIView {

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let hud = UILabel()
    private var character: CharacterView?
    private let bar = UIStackView()
    private var didFit = false

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        guard let hero = character, let img = imageView.image else { return }
        let p = g.location(in: imageView)
        let clamped = CGPoint(x: min(max(p.x, 0), img.size.width - 1),
                              y: min(max(p.y, 0), img.size.height - 1))
        hero.walk(to: clamped)
        updateHUD()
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

    private func updateHUD() {
        guard let hero = character else { return }
        let anims = hero.availableAnimIDs.map(String.init).joined(separator: "/")
        hud.text = "  人物 \(hero.spriteID) · 动作 \(hero.currentAnimID) [\(anims)] · 共 \(SpriteCatalog.ids.count) 个精灵"
    }

    init(mapID: String) {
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
            let hero = CharacterView(spriteID: "100", feet: feet)
            imageView.addSubview(hero)
            character = hero

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            scrollView.addGestureRecognizer(tap)

            let info = MapRenderer.info(mapID: mapID)
            hud.text = "  地图 \(mapID) · \(Int(img.size.width))×\(Int(img.size.height)) · \(info.objects) 物件"
            buildBar()
            updateHUD()
        } else {
            hud.text = "  地图资源缺失"
        }
    }

    private func buildBar() {
        bar.axis = .horizontal
        bar.distribution = .fillEqually
        bar.spacing = 8
        bar.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.92)
        let titles = ["上个精灵", "动作", "下个精灵"]
        let actions: [Selector] = [#selector(prevSprite), #selector(cycleAnim), #selector(nextSprite)]
        for (i, t) in titles.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            b.setTitleColor(UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1), for: .normal)
            b.addTarget(self, action: actions[i], for: .touchUpInside)
            bar.addArrangedSubview(b)
        }
        addSubview(bar)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        hud.frame = CGRect(x: 0, y: safeAreaInsets.top, width: bounds.width, height: 30)
        let barH: CGFloat = 40
        bar.frame = CGRect(x: 0, y: bounds.height - safeAreaInsets.bottom - barH,
                           width: bounds.width, height: barH)
        guard let img = imageView.image, !didFit, bounds.width > 0 else { return }
        didFit = true
        let fit = bounds.width / img.size.width
        scrollView.minimumZoomScale = min(fit, 1.0)
        scrollView.zoomScale = max(fit, 0.3)
        scrollView.contentInset = UIEdgeInsets(top: safeAreaInsets.top + 30,
                                               left: 0,
                                               bottom: safeAreaInsets.bottom + barH,
                                               right: 0)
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

    private static func num(_ v: Any) -> CGFloat? {
        if let i = v as? Int { return CGFloat(i) }
        if let d = v as? Double { return CGFloat(d) }
        if let s = v as? String { return CGFloat(Double(s) ?? 0) }
        return nil
    }
}