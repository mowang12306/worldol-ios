import UIKit

/// 场景列表：扫描包内 Assets/maps/*.json（古早版 maps305 全集），点开即用切片运行时合成。
final class MapListViewController: UITableViewController {

    private struct Scene {
        let id: String
        let size: CGSize
        let objects: Int
        let tiles: Int
    }

    private var scenes: [Scene] = []

    init() {
        super.init(style: .plain)
        title = "世界OL · 古早版"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1)
        tableView.backgroundColor = view.backgroundColor
        tableView.separatorColor = UIColor(white: 1, alpha: 0.08)
        tableView.rowHeight = 56
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")

        let header = UILabel(frame: CGRect(x: 0, y: 0, width: 0, height: 34))
        let p = PlayerModel.shared
        header.text = "  \(p.name) Lv\(p.level) · 铜钱 \(p.coin) · 背包 \(p.bag.count) 件   |   场景 \(MapRenderer.availableMapIDs().count) 张"
        header.font = UIFont.systemFont(ofSize: 11)
        header.textColor = UIColor(white: 0.6, alpha: 1)
        header.backgroundColor = view.backgroundColor
        tableView.tableHeaderView = header

        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "存档", style: .plain,
                                                             target: self, action: #selector(openSave))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let list = MapRenderer.availableMapIDs().map { id -> Scene in
                let info = MapRenderer.info(mapID: id)
                return Scene(id: id, size: info.size, objects: info.objects, tiles: info.tiles)
            }
            DispatchQueue.main.async { self?.scenes = list; self?.tableView.reloadData() }
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    @objc private func openSave() {
        let p = PlayerModel.shared
        let msg = "等级 \(p.level)  经验 \(p.exp)/\(p.expNext)\n生命 \(p.hp)/\(p.hpMax)  法力 \(p.mp)/\(p.mpMax)\n铜钱 \(p.coin)  礼券 \(p.coupon)  元宝 \(p.yuanbao)\n背包 \(p.bag.count) 件  已打怪 \(p.defeated.count) 只"
        let a = UIAlertController(title: "存档", message: msg, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in p.save() })
        a.addAction(UIAlertAction(title: "重置存档（清空进度）", style: .destructive) { _ in
            p.reset()
            self.tableView.reloadData()
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = a.popoverPresentationController {
            pop.barButtonItem = navigationItem.rightBarButtonItem
        }
        present(a, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        scenes.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let s = scenes[indexPath.row]
        var cfg = UIListContentConfiguration.subtitleCell()
        cfg.text = "\(MapRenderer.name(mapID: s.id))  \(s.id)"
        cfg.secondaryText = "\(Int(s.size.width))×\(Int(s.size.height)) · \(s.objects) 物件 · \(s.tiles) 地块"
        cfg.textProperties.color = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        cfg.textProperties.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
        cfg.secondaryTextProperties.color = UIColor(white: 0.55, alpha: 1)
        cfg.secondaryTextProperties.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        cell.contentConfiguration = cfg
        cell.backgroundColor = view.backgroundColor
        let bg = UIView()
        bg.backgroundColor = UIColor(red: 0.14, green: 0.12, blue: 0.08, alpha: 1)
        cell.selectedBackgroundView = bg
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let vc = MapSceneViewController(mapID: scenes[indexPath.row].id)
        navigationController?.pushViewController(vc, animated: true)
    }
}


