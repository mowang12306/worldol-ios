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
            if id == 32 {
                // 技能面板：每行盖一个透明按钮，点了能加点升级
                let rowH = list.rowHeight * panelScale
                for i in 0..<PanelDynamics.skillRows().count {
                    let b = UIButton(type: .custom)
                    b.frame = CGRect(x: 0, y: CGFloat(i) * rowH,
                                     width: iv.frame.width, height: rowH)
                    b.tag = i
                    b.addTarget(self, action: #selector(tapSkillRow(_:)), for: .touchUpInside)
                    sv.addSubview(b)
                }
            }
            if id == 52 {
                // 宠物面板：点了切出战宠物
                let rowH = list.rowHeight * panelScale
                for i in 0..<PanelDynamics.petRows().count {
                    let b = UIButton(type: .custom)
                    b.frame = CGRect(x: 0, y: CGFloat(i) * rowH,
                                     width: iv.frame.width, height: rowH)
                    b.tag = i
                    b.addTarget(self, action: #selector(tapPetRow(_:)), for: .touchUpInside)
                    sv.addSubview(b)
                }
            }
            imageView.addSubview(sv)
            overlays.append(sv)
        }
        if id == 2 {
            layoutEquipSlots(res)
            layoutBagItems(res)
            addShopButton()
        }
    }

    /// 背包面板右上角挂一个「商店」，点开用包内真实货架
    private func addShopButton() {
        let b = UIButton(type: .custom)
        let w: CGFloat = 62, h: CGFloat = 24
        b.frame = CGRect(x: imageView.bounds.width - w - 10, y: 34, width: w, height: h)
        b.setTitle("商店", for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        b.setTitleColor(UIColor(red: 0.96, green: 0.88, blue: 0.64, alpha: 1), for: .normal)
        b.layer.borderColor = UIColor(red: 0.68, green: 0.55, blue: 0.3, alpha: 1).cgColor
        b.layer.borderWidth = 1
        b.layer.cornerRadius = 4
        b.backgroundColor = UIColor(white: 0, alpha: 0.35)
        b.addTarget(self, action: #selector(tapShop), for: .touchUpInside)
        imageView.addSubview(b)
        overlays.append(b)
    }

    @objc private func tapShop() {
        let vc = ShopViewController(shops: GameData.shared.shops, defaultId: 2000)
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }

    /// 背包：把物品图鉴里的图标画进 .ui 里那些空的图标格
    private func layoutBagItems(_ res: UIRenderResult) {
        let bag = PlayerModel.shared.bag
        guard !bag.isEmpty else { return }
        let cells = res.slots.filter { $0.minY >= 290 }
        for (i, slot) in cells.enumerated() {
            guard i < bag.count else { break }
            let rect = CGRect(x: slot.minX * panelScale, y: slot.minY * panelScale,
                              width: slot.width * panelScale, height: slot.height * panelScale)
            guard rect.width > 14, rect.height > 14 else { continue }
            let e = bag[i]
            guard let it = GameData.shared.item(id: e.id) else { continue }

            let cell = UIView(frame: rect)
            cell.isUserInteractionEnabled = true
            cell.tag = i
            cell.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapBagItem(_:))))

            if let cg = ImageSetRes.get(it.icon)?.frame(0) {
                let iv = UIImageView(image: UIImage(cgImage: cg))
                let side = min(rect.width, rect.height) * 0.82
                iv.frame = CGRect(x: (rect.width - side) / 2, y: (rect.height - side) / 2 * 0.8,
                                  width: side, height: side)
                iv.contentMode = .scaleAspectFit
                cell.addSubview(iv)
            } else {
                let l = UILabel(frame: CGRect(x: 0, y: rect.height * 0.2, width: rect.width, height: rect.height * 0.5))
                l.text = String(it.name.prefix(1))
                l.font = .systemFont(ofSize: max(8, rect.height * 0.34))
                l.textColor = UIColor(red: 0.93, green: 0.86, blue: 0.62, alpha: 1)
                l.textAlignment = .center
                cell.addSubview(l)
            }

            if e.count > 1 {
                let c = UILabel(frame: CGRect(x: rect.width * 0.4, y: rect.height * 0.62,
                                              width: rect.width * 0.6, height: rect.height * 0.38))
                c.text = "\(e.count)"
                c.font = .systemFont(ofSize: max(7, rect.height * 0.26), weight: .bold)
                c.textColor = .white
                c.textAlignment = .right
                cell.addSubview(c)
            }

            imageView.addSubview(cell)
            overlays.append(cell)
        }
    }

    /// 角色装备位：把身上的装备画进背包面板上半区的格子里
    private func layoutEquipSlots(_ res: UIRenderResult) {
        let slots = res.slots.filter { $0.minY < 290 }.sorted { a, b in
            a.minY == b.minY ? a.minX < b.minX : a.minY < b.minY
        }
        guard !slots.isEmpty else { return }
        let eq = PlayerModel.shared.equipped
        let worn = EquipSlot.allCases.compactMap { s -> (EquipSlot, Int)? in
            guard let id = eq[s.rawValue] else { return nil }
            return (s, id)
        }
        for (i, slot) in slots.enumerated() where i < worn.count {
            let (es, id) = worn[i]
            guard let it = GameData.shared.item(id: id) else { continue }
            let rect = CGRect(x: slot.minX * panelScale, y: slot.minY * panelScale,
                              width: slot.width * panelScale, height: slot.height * panelScale)
            guard rect.width > 14, rect.height > 14 else { continue }

            let cell = UIView(frame: rect)
            cell.backgroundColor = UIColor(red: 0.10, green: 0.09, blue: 0.07, alpha: 0.30)
            cell.layer.cornerRadius = 3
            cell.isUserInteractionEnabled = true
            cell.tag = EquipSlot.allCases.firstIndex(of: es) ?? 0
            cell.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapEquipSlot(_:))))

            if let cg = ImageSetRes.get(it.icon)?.frame(0) {
                let iv = UIImageView(image: UIImage(cgImage: cg))
                let side = min(rect.width, rect.height) * 0.82
                iv.frame = CGRect(x: (rect.width - side) / 2, y: (rect.height - side) / 2,
                                  width: side, height: side)
                iv.contentMode = .scaleAspectFit
                cell.addSubview(iv)
            } else {
                let l = UILabel(frame: CGRect(x: 0, y: rect.height * 0.2, width: rect.width, height: rect.height * 0.5))
                l.text = String(it.name.prefix(1))
                l.font = .systemFont(ofSize: max(8, rect.height * 0.34))
                l.textColor = UIColor(red: 0.93, green: 0.86, blue: 0.62, alpha: 1)
                l.textAlignment = .center
                cell.addSubview(l)
            }
            imageView.addSubview(cell)
            overlays.append(cell)
        }
    }

    @objc private func tapEquipSlot(_ g: UITapGestureRecognizer) {
        guard let cell = g.view, cell.tag < EquipSlot.allCases.count else { return }
        let slot = EquipSlot.allCases[cell.tag]
        let p = PlayerModel.shared
        guard let id = p.equipped[slot.rawValue], let it = GameData.shared.item(id: id) else { return }
        let alert = UIAlertController(title: it.name,
                                      message: "\(slot.rawValue)  ·  战力 +\(it.equipPower)\n\(it.info)",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "卸下", style: .default) { _ in
            let r = p.unequip(slot: slot)
            self.cache.removeValue(forKey: 2)
            self.show()
            self.toast(r)
        })
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    /// 点背包格子：显示物品详情，可用的药就吃一颗
    @objc private func tapBagItem(_ g: UITapGestureRecognizer) {
        guard let cell = g.view, cell.tag < PlayerModel.shared.bag.count else { return }
        let e = PlayerModel.shared.bag[cell.tag]
        guard let it = GameData.shared.item(id: e.id) else { return }

        let alert = UIAlertController(title: "\(it.name) x\(e.count)",
                                      message: "\(it.info)\n单价 \(it.price)  ·  品质 \(it.grade)",
                                      preferredStyle: .alert)
        if it.isEquipable {
            alert.message = "\(it.info)\n\(it.equipSlot?.rawValue ?? "")  ·  战力 +\(it.equipPower)  ·  品质 \(it.grade)"
            let wornSlot = PlayerModel.shared.slotOfEquipped(it.id)
            if let slot = wornSlot {
                alert.addAction(UIAlertAction(title: "卸下", style: .default) { _ in
                    let r = PlayerModel.shared.unequip(slot: slot)
                    self.cache.removeValue(forKey: 2)
                    self.show()
                    self.toast(r)
                })
            } else {
                alert.addAction(UIAlertAction(title: "装备", style: .default) { _ in
                    let r = PlayerModel.shared.equip(it)
                    self.cache.removeValue(forKey: 2)
                    self.show()
                    self.toast(r)
                })
            }
        }
        if it.type == 28 || it.name.contains("药") || it.name.contains("丹") {
            alert.addAction(UIAlertAction(title: "使用", style: .default) { _ in
                let p = PlayerModel.shared
                p.usePotion(it)
                self.cache.removeValue(forKey: 2)
                self.show()
            })
        }
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    /// 点技能行：看等级与花费，够点就直接升
    @objc private func tapSkillRow(_ b: UIButton) {
        let p = PlayerModel.shared
        let i = b.tag
        guard i >= 0, i < p.learned.count else { return }
        let (sk, lv) = p.learned[i]
        let cost = p.skillCost(i)
        let msg = "Lv \(lv)/\(sk.maxLevel)  ·  \(PanelDynamics.typeName(sk.type))\n升级需 \(cost) 技能点，现有 \(p.sp)"
        let alert = UIAlertController(title: sk.name, message: msg, preferredStyle: .alert)
        if lv < sk.maxLevel && p.sp >= cost {
            alert.addAction(UIAlertAction(title: "升级", style: .default) { _ in
                let r = p.upgradeSkill(i)
                self.cache.removeValue(forKey: 32)
                self.show()
                self.toast(r)
            })
        }
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func tapPetRow(_ b: UIButton) {
        let p = PlayerModel.shared
        let i = b.tag
        guard i >= 0, i < p.pets.count else { return }
        let pet = p.pets[i]
        let isActive = p.activePetIndex == i
        let msg = "\(pet.quality) · \(pet.family) · \(pet.grade)阶\n生命 \(pet.hp)  法力 \(pet.mp)  成长 \(pet.grow)\n攻击 \(pet.attackMin)~\(pet.attackMax)"
        let alert = UIAlertController(title: pet.name, message: msg, preferredStyle: .alert)
        if !isActive {
            alert.addAction(UIAlertAction(title: "出战", style: .default) { _ in
                p.activePetIndex = i
                p.save()
                self.cache.removeValue(forKey: 52)
                self.show()
                self.toast("\(pet.name) 出战")
            })
        } else {
            alert.addAction(UIAlertAction(title: "收回", style: .default) { _ in
                p.activePetIndex = -1
                p.save()
                self.cache.removeValue(forKey: 52)
                self.show()
                self.toast("\(pet.name) 收回")
            })
        }
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    private func toast(_ text: String) {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: 13, weight: .medium)
        l.textColor = UIColor(red: 0.96, green: 0.90, blue: 0.70, alpha: 1)
        l.backgroundColor = UIColor(red: 0.10, green: 0.08, blue: 0.05, alpha: 0.92)
        l.textAlignment = .center
        l.numberOfLines = 2
        l.layer.cornerRadius = 6
        l.clipsToBounds = true
        l.alpha = 0
        l.frame = CGRect(x: 20, y: view.bounds.midY - 30, width: view.bounds.width - 40, height: 52)
        l.autoresizingMask = [.flexibleWidth, .flexibleTopMargin, .flexibleBottomMargin]
        view.addSubview(l)
        UIView.animate(withDuration: 0.18, animations: { l.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.5, delay: 1.1, animations: { l.alpha = 0 }) { _ in
                l.removeFromSuperview()
            }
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
