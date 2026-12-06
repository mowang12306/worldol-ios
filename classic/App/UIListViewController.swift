import UIKit

/// 原版界面浏览：把 assets/ui/<id>.ui 解析并渲染成图片
final class UIListViewController: UIViewController {

    private static let ids: [Int] = {
        guard let dir = Bundle.main.url(forResource: "ui", withExtension: nil, subdirectory: "Assets"),
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return files.filter { $0.hasSuffix(".ui") }
            .compactMap { Int(($0 as NSString).deletingPathExtension) }
            .sorted()
    }()

    private let imageView = UIImageView()
    private let titleLabel = UILabel()
    private let bar = UIStackView()
    private var index = 0
    private var cache: [Int: UIImage] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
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

        if let want = UIListViewController.ids.firstIndex(of: 61) { index = want }
        show()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        let bottom = view.safeAreaInsets.bottom
        titleLabel.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: 28)
        bar.frame = CGRect(x: 0, y: view.bounds.height - bottom - 44, width: view.bounds.width, height: 44)
        let h = view.bounds.height - top - 28 - bottom - 44
        imageView.frame = CGRect(x: 0, y: top + 28, width: view.bounds.width, height: max(0, h))
    }

    @objc private func prevUI() { shift(-1) }
    @objc private func nextUI() { shift(1) }
    @objc private func close() { dismiss(animated: true) }

    private func shift(_ d: Int) {
        guard !UIListViewController.ids.isEmpty else { return }
        index = (index + d + UIListViewController.ids.count) % UIListViewController.ids.count
        show()
    }

    private func show() {
        guard index < UIListViewController.ids.count else {
            titleLabel.text = "没有 ui 资源"
            return
        }
        let id = UIListViewController.ids[index]
        titleLabel.text = "界面 \(id) · \(UIParserPreview.name(of: id)) [\(index + 1)/\(UIListViewController.ids.count)]"
        if let img = cache[id] {
            imageView.image = img
            return
        }
        imageView.image = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let img = UIRenderer.render(uiID: id)
            DispatchQueue.main.async {
                self.cache[id] = img
                if self.index < UIListViewController.ids.count,
                   UIListViewController.ids[self.index] == id {
                    self.imageView.image = img
                }
            }
        }
    }
}

enum UIParserPreview {
    static func name(of id: Int) -> String {
        switch id {
        case 61: return "佣兵列表"
        case 88: return "系统设置"
        default: return "界面"
        }
    }
}