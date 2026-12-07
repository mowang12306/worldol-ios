import UIKit

/// 原版界面：把 assets/ui/<id>.ui 解析并渲染，运行时列表（技能/宠物）叠在对应位置可滚动
final class UIListViewController: UIViewController {

    private static let ids: [Int] = {
        guard let dir = Bundle.main.url(forResource: "ui", withExtension: nil, subdirectory: "Assets"),
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return files.filter { $0.hasSuffix(".ui") }
            .compactMap { Int(($0 as NSString).deletingPathExtension) }
            .sorted()
    }()

    /// 面板名（来自 .ui 里的标题文字，写死的是人工核过的几个）
    static func title(of id: Int) -> String {
        switch id {
        case 2: return "背包"
        case 3: return "角色"
        case 32: return "技能"
        case 36: return "技能商店"
        case 43: return "邮件"
        case 44: return "邮件列表"
        case 52: return "宠物"
        case 61: return "佣兵列表"
        case 62: return "佣兵属性"
        case 88: return "设置"
        case 95: return "仓库"
        case 108: return "画面设置"
        case 111, 120, 130: return "聊天"
        case 178: return "地图"
        case 201: return "合成装备"
        case 309: return "神秘商店"
        default: return "界面 \(id)"
        }
    }

    private let imageView = UIImageView()
    private let titleLabel = UILabel()
    private let bar = UIStackView()
    private var overlays: [UIView] = []
    private var index = 0
    private var cache: [Int: UIRenderResult] = [:]
    private let startID: Int?
    private var panelScale: CGFloat = 1

    init(startID: Int? = nil) {
        self.startID = startID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)

        imageView.contentMode = .scaleToFill
        imageView.backgroundColor = .black
        imageView.clipsToBounds = true
        view.addSubview(imageView)

        titleLabel.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textAlignment = .center
        titleLabel.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.95)
        view.addSubview(titleLabel)

        bar.axis = .horizontal
        bar.distribution = .fillEqually
        bar.spacing = 8
        bar.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.95)
        let titles = ["上一个", "关闭", "下一个"]
        let acts: [Selector] = [#selector(prevUI), #selector(close), #selector(nextUI)]
        for (i, t) in titles.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            b.setTitleColor(UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1), for: .normal)
            b.addTarget(self, action: acts[i], for: .touchUpInside)
            bar.addArrangedSubview(b)
        }
        view.addSubview(bar)

        if let s = startID, let i = UIListViewController.ids.firstIndex(of: s) {
            index = i
        } else if let want = UIListViewController.ids.firstIndex(of: 61) {
            index = want
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTapImage))
        imageView.isUserInteractionEnabled = true
        imageView.addGestureRecognizer(tap)
        show()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        let bottom = view.safeAreaInsets.bottom
        let barH: CGFloat = 44
        titleLabel.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: 28)
        bar.frame = CGRect(x: 0, y: view.bounds.height - bottom - barH, width: view.bounds.width, height: barH)

        let areaY = top + 28
        let areaH = max(0, view.bounds.height - bottom - barH - areaY)
        let scale = min(view.bounds.width / UIRenderer.screen.width, areaH / UIRenderer.screen.height)
        let w = UIRenderer.screen.width * scale
        let h = UIRenderer.screen.height * scale
        imageView.frame = CGRect(x: (view.bounds.width - w) / 2, y: areaY + (areaH - h) / 2, width: w, height: h)
        panelScale = scale
        layoutOverlays()
    }

    @objc private func prevUI() { shift(-1) }
    @objc private func nextUI() { shift(1) }
    @objc private func close() { dismiss(animated: true) }

    @objc private func onTapImage() {
        if startID != nil { dismiss(animated: true) }
    }

    private func shift(_ d: Int) {
        guard !UIListViewController.ids.isEmpty else { return }
        index = (index + d + UIListViewController.ids.count) % UIListViewController.ids.count
        show()
    }

    private func layoutOverlays() {
        for v in overlays {
            v.removeFromSuperview()
        }
        overlays.removeAll()
        guard index < UIListViewController.ids.count else { return }
        let id = UIListViewController.ids[index]
        guard let res = cache[id] else { return }
        for list in res.lists {
            let sv = UIScrollView(frame: CGRect(x: list.rect.minX * panelScale,
                                                y: list.rect.minY * panelScale,
                                                width: list.rect.width * panelScale,
                                                height: list.rect.height * panelScale))
            sv.showsVerticalScrollIndicator = true
            sv.indicatorStyle = .white
            sv.backgroundColor = .clear
            let iv = UIImageView(image: list.image)
            iv.frame = CGRect(x: 0, y: 0,
                              width: list.rect.width * panelScale,
                              height: list.image.size.height * panelScale)
            iv.contentMode = .scaleToFill
            sv.contentSize = iv.frame.size
            sv.addSubview(iv)
            imageView.addSubview(sv)
            overlays.append(sv)
        }
    }

    private func show() {
        guard index < UIListViewController.ids.count else {
            titleLabel.text = "没有 ui 资源"
            return
        }
        let id = UIListViewController.ids[index]
        titleLabel.text = "\(id) · \(UIListViewController.title(of: id))  [\(index + 1)/\(UIListViewController.ids.count)]"
        if let res = cache[id] {
            imageView.image = res.image
            layoutOverlays()
            return
        }
        imageView.image = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let res = UIRenderer.render(uiID: id)
            DispatchQueue.main.async {
                if let r = res { self.cache[id] = r }
                if self.index < UIListViewController.ids.count,
                   UIListViewController.ids[self.index] == id {
                    self.imageView.image = res?.image
                    self.layoutOverlays()
                }
            }
        }
    }
}

enum UIParserPreview {
    static func name(of id: Int) -> String { UIListViewController.title(of: id) }
}