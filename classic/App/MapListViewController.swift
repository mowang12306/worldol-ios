import UIKit

/// 场景列表：扫描包内 Assets/maps/*.json（古早版 maps305 全集），点开即用切片运行时合成。
final class MapListViewController: UITableViewController {

    private struct Scene {
        let id: String
        let entryName: String?
        let size: CGSize
        let objects: Int
        let tiles: Int
    }

    private var scenes: [Scene] = []
    private var worldScenes: [Scene] = []
    private var worldSceneIDs = Set<String>()
    private var sceneByID: [String: Scene] = [:]
    private var haveIDs = Set<String>()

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
            let ids = MapRenderer.availableMapIDs()
            let list = ids.map { id -> Scene in
                let info = MapRenderer.info(mapID: id)
                return Scene(id: id, entryName: nil, size: info.size, objects: info.objects, tiles: info.tiles)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.scenes = list
                self.haveIDs = Set(ids)
                self.sceneByID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })

                var world: [Scene] = []
                for area in GameData.shared.worldAreas {
                    for entry in area.entries {
                        let fileID = MapRenderer.fileID(worldEntry: entry) ?? String(entry.id)
                        let matched = self.sceneByID[fileID]
                        world.append(Scene(
                            id: fileID,
                            entryName: entry.name,
                            size: matched?.size ?? .zero,
                            objects: matched?.objects ?? 0,
                            tiles: matched?.tiles ?? 0
                        ))
                    }
                }
                self.worldScenes = world
                self.worldSceneIDs = Set(world.map { $0.id })
                self.tableView.reloadData()
            }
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

    private var worldAreas: [WorldArea] { GameData.shared.worldAreas }

    /// 世界地图之外的本土场景
    private var otherScenes: [Scene] {
        scenes.filter { !worldSceneIDs.contains($0.id) }
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        worldAreas.count + 1
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if section < worldAreas.count {
            let a = worldAreas[section]
            return "区域 \(a.area) · \(a.entries.count) 处"
        }
        return otherScenes.isEmpty ? nil : "其它场景 · \(otherScenes.count) 处"
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section < worldAreas.count { return worldAreas[section].entries.count }
        return otherScenes.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        var cfg = UIListContentConfiguration.subtitleCell()

        if indexPath.section < worldAreas.count {
            let e = worldAreas[indexPath.section].entries[indexPath.row]
            let scene = worldScenes[indexPath.row]
            let have = haveIDs.contains(scene.id)
            cfg.text = have ? e.name : "\(e.name)   · 未收录"
            let first = e.desc.split(separator: "\n").first.map(String.init) ?? ""
            cfg.secondaryText = String(first.prefix(46))
            cfg.textProperties.color = have
                ? UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
                : UIColor(white: 0.42, alpha: 1)
        } else {
            let s = otherScenes[indexPath.row]
            cfg.text = "\(MapRenderer.name(mapID: s.id))  \(s.id)"
            cfg.secondaryText = "\(Int(s.size.width))×\(Int(s.size.height)) · \(s.objects) 物件 · \(s.tiles) 地块"
            cfg.textProperties.color = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        }

        cfg.textProperties.font = .systemFont(ofSize: 15, weight: .medium)
        cfg.secondaryTextProperties.color = UIColor(white: 0.55, alpha: 1)
        cfg.secondaryTextProperties.font = .systemFont(ofSize: 11)
        cell.contentConfiguration = cfg
        cell.backgroundColor = view.backgroundColor
        let bg = UIView()
        bg.backgroundColor = UIColor(red: 0.14, green: 0.12, blue: 0.08, alpha: 1)
        cell.selectedBackgroundView = bg
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        var target: String?
        if indexPath.section < worldAreas.count {
            let e = worldAreas[indexPath.section].entries[indexPath.row]
            let scene = worldScenes[indexPath.row]
            let id = scene.id
            if haveIDs.contains(id) {
                target = id
            } else {
                let a = UIAlertController(title: e.name,
                                          message: "这张图（世界条目 \(e.id)，本地地图号 \(id)）不在古早版包内，本地只有 \(haveIDs.count) 张。\n\n\(e.desc.prefix(120))",
                                          preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "知道了", style: .cancel))
                present(a, animated: true)
            }
        } else {
            target = otherScenes[indexPath.row].id
        }
        guard let id = target else { return }
        let vc = MapSceneViewController(mapID: id)
        navigationController?.pushViewController(vc, animated: true)
    }
}
