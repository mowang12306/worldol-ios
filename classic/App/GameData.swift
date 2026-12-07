import Foundation

/// 技能表一行（来自 assets/bundle/data/releases/*/pets/skills.json 的折叠结果）
struct SkillInfo {
    let id: Int
    let name: String
    let type: Int
    let maxLevel: Int
}

/// 宠物模板一行（来自 pets/pets.json）
struct PetInfo {
    let name: String
    let grade: Int
    let family: String
    let quality: String
    let level: Int
    let hp: Int
    let mp: Int
    let icon: Int
    let attackMin: Int
    let attackMax: Int
    let grow: Int
}

/// 怪物配置一行（来自 reference305/monsters.json）
struct PlayerNpc {
    let id: Int
    let name: String
    let job: String
    let level: Int
    let camp: String
    let trait: String
    let rate: Double
    let hours: [Int]
}

struct ShopRow {
    let item: Int
    let price: Int
}

struct ShopInfo {
    let id: Int
    let name: String
    let rows: [ShopRow]
}

struct MonsterInfo {
    let id: Int
    let name: String
    let level: Int
    let hp: Int
    let mp: Int
    let atkMin: Int
    let atkMax: Int
    let def: Int
    let speed: Int
    let hit: Int
    /// 原版 icon1（对应 ani2 的 sprite_<icon>.spr）
    let sprite: String

    var expReward: Int { max(8, level * 6 + hp / 20) }
}

/// 物品一行（来自 reference305/items.json）
struct ItemInfo {
    let id: Int
    let name: String
    let icon: Int
    let type: Int
    let grade: Int
    let price: Int
    let stack: Int
    let info: String
}

/// 装备位（顺序用原版 items.json 的 type 推出来：0 头 1 身 2 腿 3 肩 4 腰 6 鞋 7 手 8 项链 9 戒指 11 坐骑 24 盾，13~23 是各类武器）
enum EquipSlot: String, CaseIterable {
    case head = "头盔"
    case body = "护甲"
    case leg = "腿甲"
    case shoulder = "护肩"
    case waist = "腰带"
    case foot = "鞋靴"
    case hand = "护手"
    case neck = "项链"
    case ring = "戒指"
    case mount = "坐骑"
    case shield = "盾牌"
    case weapon = "武器"
    case fashion = "时装"
}

extension ItemInfo {
    var equipSlot: EquipSlot? {
        switch type {
        case 0: return .head
        case 1: return .body
        case 2: return .leg
        case 3: return .shoulder
        case 4: return .waist
        case 6: return .foot
        case 7: return .hand
        case 8: return .neck
        case 9: return .ring
        case 11: return .mount
        case 24: return .shield
        case 12: return .fashion
        case 13...23: return .weapon
        default: return nil
        }
    }

    /// 能穿的装备（可堆叠的是材料/消耗品，跳过）
    var isEquipable: Bool { equipSlot != nil && stack <= 1 }

    /// 装备战力：品质 + 价钱的粗估
    var equipPower: Int { 1 + grade * 3 + max(0, price) / 150 }
}

/// 世界地图一条（base/worldMaps.json 折叠而来，id 即本地地图号）
struct WorldEntry {
    let id: Int
    let name: String
    let desc: String
}

/// 世界地图一个区域
struct WorldArea {
    let area: Int
    let entries: [WorldEntry]
}

/// NPC 一行（来自 npcs/npcs.json，坐标是 24px 格）
struct NpcInfo {
    let id: Int
    let name: String
    let x: Int
    let y: Int
    let icon: Int
    let talk: String
    let type: Int
}

final class GameData {
    static let shared = GameData()

    private(set) var skills: [SkillInfo] = []
    private(set) var pets: [PetInfo] = []
    private(set) var monsters: [MonsterInfo] = []
    private(set) var items: [ItemInfo] = []
    private(set) var npcsByMap: [String: [NpcInfo]] = [:]
    private(set) var worldAreas: [WorldArea] = []
    /// 升级经验曲线（expcurve/levels.json：1~97 级）
    private(set) var shops: [ShopInfo] = []
    private(set) var players: [PlayerNpc] = []
    private(set) var expNeeds: [Int: Int] = [:]
    private(set) var spOnUp: [Int: Int] = [:]

    private init() {
        load()
    }

    private func dir() -> URL? {
        Bundle.main.url(forResource: "gamedata", withExtension: nil, subdirectory: "Assets")
    }

    private func load() {
        guard let d = dir() else { return }
        if let data = try? Data(contentsOf: d.appendingPathComponent("skills.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            skills = arr.compactMap { o in
                guard let id = o["id"] as? Int, let name = o["name"] as? String else { return nil }
                return SkillInfo(id: id, name: name,
                                 type: o["type"] as? Int ?? 0,
                                 maxLevel: o["maxLevel"] as? Int ?? 1)
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("pets.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            pets = arr.compactMap { o in
                guard let name = o["name"] as? String, !name.isEmpty else { return nil }
                return PetInfo(name: name,
                               grade: o["grade"] as? Int ?? 0,
                               family: o["family"] as? String ?? "",
                               quality: o["quality"] as? String ?? "",
                               level: o["level"] as? Int ?? 1,
                               hp: o["hp"] as? Int ?? 0,
                               mp: o["mp"] as? Int ?? 0,
                               icon: o["icon"] as? Int ?? 0,
                               attackMin: o["attackMin"] as? Int ?? 1,
                               attackMax: o["attackMax"] as? Int ?? 2,
                               grow: o["grow"] as? Int ?? 0)
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("monsters.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            monsters = arr.compactMap { o in
                guard let name = o["name"] as? String, !name.isEmpty else { return nil }
                return MonsterInfo(id: o["id"] as? Int ?? 0,
                                   name: name,
                                   level: o["level"] as? Int ?? 1,
                                   hp: o["hpMax"] as? Int ?? 100,
                                   mp: o["mpMax"] as? Int ?? 0,
                                   atkMin: o["atkMin"] as? Int ?? 1,
                                   atkMax: o["atkMax"] as? Int ?? 1,
                                   def: o["def_str"] as? Int ?? 0,
                                   speed: o["speed"] as? Int ?? 100,
                                   hit: o["hitrate"] as? Int ?? 60,
                                   sprite: String(describing: o["icon1"] ?? ""))
            }
        }
        loadNpcs(d)
        if let data = try? Data(contentsOf: d.appendingPathComponent("worldmaps.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            worldAreas = arr.compactMap { o in
                guard let area = o["area"] as? Int,
                      let rows = o["entries"] as? [[String: Any]] else { return nil }
                let ents = rows.compactMap { e -> WorldEntry? in
                    guard let id = e["id"] as? Int, let nm = e["name"] as? String, !nm.isEmpty else { return nil }
                    return WorldEntry(id: id, name: nm, desc: e["desc"] as? String ?? "")
                }
                return ents.isEmpty ? nil : WorldArea(area: area, entries: ents)
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("players.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            players = arr.compactMap { o in
                guard let id = o["id"] as? Int, let nm = o["name"] as? String, !nm.isEmpty else { return nil }
                return PlayerNpc(id: id, name: nm,
                                 job: o["job"] as? String ?? "",
                                 level: o["level"] as? Int ?? 1,
                                 camp: o["camp"] as? String ?? "",
                                 trait: o["trait"] as? String ?? "",
                                 rate: o["rate"] as? Double ?? 0.5,
                                 hours: o["hours"] as? [Int] ?? [])
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("shops.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            shops = arr.compactMap { o in
                guard let id = o["id"] as? Int, let nm = o["name"] as? String,
                      let raw = o["rows"] as? [[String: Any]] else { return nil }
                let rows = raw.compactMap { r -> ShopRow? in
                    guard let i = r["item"] as? Int, let p = r["price"] as? Int else { return nil }
                    return ShopRow(item: i, price: p)
                }
                return rows.isEmpty ? nil : ShopInfo(id: id, name: nm, rows: rows)
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("expcurve.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            for o in arr {
                guard let lv = o["level"] as? Int, let need = o["need"] as? Int else { continue }
                expNeeds[lv] = need
                spOnUp[lv] = o["sp"] as? Int ?? 0
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("items.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            items = arr.compactMap { o in
                guard let name = o["name"] as? String, !name.isEmpty else { return nil }
                return ItemInfo(id: o["id"] as? Int ?? 0,
                                name: name,
                                icon: o["icon"] as? Int ?? 0,
                                type: o["type"] as? Int ?? 0,
                                grade: o["grade"] as? Int ?? 0,
                                price: o["price"] as? Int ?? 0,
                                stack: o["stack"] as? Int ?? 1,
                                info: o["info"] as? String ?? "")
            }
        }
    }

    private func loadNpcs(_ dir: URL) {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("npcs.json")),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        var out: [String: [NpcInfo]] = [:]
        for (mapID, v) in obj {
            guard let d = v as? [String: Any], let rows = d["npcs"] as? [[String: Any]] else { continue }
            out[mapID] = rows.compactMap { o in
                let nm = (o["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if nm.isEmpty { return nil }
                return NpcInfo(id: o["id"] as? Int ?? 0, name: nm,
                               x: o["x"] as? Int ?? 0, y: o["y"] as? Int ?? 0,
                               icon: o["icon"] as? Int ?? 0,
                               talk: o["talk"] as? String ?? "",
                               type: o["type"] as? Int ?? 0)
            }
        }
        npcsByMap = out
    }

    /// 从 level 升到 level+1 需要多少经验（表里没有就按上一级 ×1.25 兜底）
    func expNeed(level: Int) -> Int {
        if let v = expNeeds[level], v > 0 { return v }
        let last = expNeeds.keys.max() ?? 1
        if level > last {
            let base = Double(expNeeds[last] ?? 200)
            return Int(base * pow(1.18, Double(level - last)))
        }
        return 200
    }

    /// 升到 level 时给多少技能点
    func spOnUpgrade(to level: Int) -> Int {
        spOnUp[level] ?? (level <= 1 ? 10 : 10 + level * 5)
    }

    /// 地图难度：优先从世界地图地名里的“（30级）”取，没有就按地图号估
    func mapLevel(mapID: String) -> Int {
        for a in worldAreas {
            for e in a.entries where String(e.id) == mapID {
                if let r = e.name.range(of: "（\\d+级）", options: .regularExpression) {
                    let digits = e.name[r].filter { $0.isNumber }
                    if let v = Int(digits), v > 0 { return v }
                }
                if let r = e.name.range(of: "LV\\d+", options: .regularExpression) {
                    let digits = e.name[r].filter { $0.isNumber }
                    if let v = Int(digits), v > 0 { return v }
                }
            }
        }
        return 8 + (abs(Int(mapID) ?? 1) % 60) * 2
    }

    /// 通用商店：id 2000 是杂货，23 是宠物蛋
    var generalShop: ShopInfo? {
        shops.first { $0.id == 2000 } ?? shops.first
    }

    /// 宠物蛋名去壳后找同名宠物：先精确同名，再按包含关系取最短名
    func pet(forEgg name: String) -> PetInfo? {
        var base = name
        for w in ["宠物蛋", "新手宠物", "宠物", "蛋"] { base = base.replacingOccurrences(of: w, with: "") }
        base = base.trimmingCharacters(in: .whitespaces)
        guard !base.isEmpty else { return nil }
        if let exact = pets.first(where: { $0.name == base }) { return exact }
        let cands = pets.filter { $0.name.contains(base) || base.contains($0.name) }
        return cands.min { $0.name.count < $1.name.count }
    }

    func item(id: Int) -> ItemInfo? {
        items.first { $0.id == id }
    }

    func npcs(mapID: String) -> [NpcInfo] {
        npcsByMap[mapID] ?? []
    }

    /// 按地图号 + 序号取一只怪物：同一张图的怪固定，等级围绕该图难度梯度浮动
    func monster(mapID: String, index: Int, mapSeed: Int) -> MonsterInfo? {
        guard !monsters.isEmpty else { return nil }
        let seed = (Int(mapID) ?? 0) &* 7919 &+ mapSeed &+ index &* 131
        let base = mapLevel(mapID: mapID)
        let lo = max(1, base - 10)
        let hi = base + 14
        let band = monsters.filter { $0.level >= lo && $0.level <= hi }
        let pool = band.isEmpty ? monsters : band
        return pool[abs(seed) % pool.count]
    }
}

/// 人物数据模型：技能面板 / 宠物面板 / 背包面板 / 战斗都从这里取数，存档落在 UserDefaults
final class PlayerModel {
    static let shared = PlayerModel()

    var name = "无名"
    var level = 124
    var sp = 120
    var hp = 1860
    var hpMax = 1860
    var mp = 640
    var mpMax = 640
    var exp = 1240
    var expNext = 3200
    var coin = 1240
    var coupon = 125
    var yuanbao = 126

    /// 已学技能（技能, 当前等级）
    private(set) var learned: [(SkillInfo, Int)] = []
    /// 名下宠物
    private(set) var pets: [PetInfo] = []
    /// 打掉的怪：地图号#序号
    private(set) var defeated = Set<String>()
    /// 背包：物品 id 与数量，顺序即格子顺序
    private(set) var bag: [(id: Int, count: Int)] = []
    /// 已装备：槽位名 -> 物品 id
    private(set) var equipped: [String: Int] = [:]
    /// 已孵化的宠物（按宠物表 id 记）
    private(set) var hatched: [String] = []
    /// 出战宠物下标（-1 = 不带）
    var activePetIndex = 0

    private let saveKey = "wol.save.v1"

    private init() {
        load()
        if expNext <= 0 { expNext = GameData.shared.expNeed(level: level) }
        buildLearned()
        buildPets()
        if bag.isEmpty { seedBag() }
    }

    /// 新档先塞几件基础物品，让背包不是空的
    private func seedBag() {
        let want = ["灵草", "活力药草", "回城卷", "金创药", "凝神丹"]
        for n in want {
            if let it = GameData.shared.items.first(where: { $0.name == n }) {
                bag.append((it.id, 1 + (it.id % 5)))
            }
        }
        if bag.isEmpty {
            for it in GameData.shared.items.prefix(5) { bag.append((it.id, 1)) }
        }
        // 再塞三件新手装备，让装备位不是空的
        for slot in [EquipSlot.weapon, .body, .head] {
            if let it = GameData.shared.items.first(where: { $0.equipSlot == slot && $0.isEquipable && $0.grade <= 2 }) {
                bag.append((it.id, 1))
            }
        }
        save()
    }

    /// 出战的那只宠物
    var activePet: PetInfo? {
        guard activePetIndex >= 0, activePetIndex < pets.count else { return nil }
        return pets[activePetIndex]
    }

    /// 身上的装备战力合计
    var equipmentPower: Int {
        equipped.values.reduce(0) { $0 + (GameData.shared.item(id: $1)?.equipPower ?? 0) }
    }

    /// 当前穿着的时装（时装槽）
    var fashionItem: ItemInfo? {
        guard let id = equipped[EquipSlot.fashion.rawValue] else { return nil }
        return GameData.shared.item(id: id)
    }

    /// 时装外观精灵：电玩英雄（15188/15209 共用同一套外观，对应 sprite 15188）
    var fashionSpriteID: String? {
        guard let it = fashionItem, it.id == 15188 || it.id == 15209 else { return nil }
        return "15188"
    }

    /// 时装「基础生命/法力吸收」：15209 为 100/100，命中时回蓝回血
    var fashionAbsorb: Int { fashionItem?.id == 15209 ? 100 : 0 }

    /// 某物品当前装备在哪个槽位（没穿返回 nil）
    func slotOfEquipped(_ id: Int) -> EquipSlot? {
        guard let slotName = equipped.first(where: { $0.value == id })?.key else { return nil }
        return EquipSlot(rawValue: slotName)
    }

    /// 穿装备：从背包拿走一件，旧的就回背包
    @discardableResult
    func equip(_ it: ItemInfo) -> String {
        guard let slot = it.equipSlot else { return "\(it.name) 不能装备" }
        guard let bi = bag.firstIndex(where: { $0.id == it.id }) else { return "背包里没有 \(it.name)" }
        if let old = equipped[slot.rawValue], old != it.id, bag.count < 60,
           let oi = GameData.shared.item(id: old) {
            bag.append((old, 1))
            _ = oi
        }
        bag[bi].count -= 1
        if bag[bi].count <= 0 { bag.remove(at: bi) }
        equipped[slot.rawValue] = it.id
        save()
        return "已装备 \(it.name)（\(slot.rawValue)）"
    }

    /// 卸下某格
    @discardableResult
    func unequip(slot: EquipSlot) -> String {
        guard let id = equipped.removeValue(forKey: slot.rawValue) else { return "\(slot.rawValue) 是空的" }
        if bag.count < 60 { bag.append((id, 1)) }
        save()
        return "已卸下 \(GameData.shared.item(id: id)?.name ?? "装备")"
    }

    /// 掉落入包，同类叠加
    /// 买一件，返回提示文字
    func buy(item id: Int, price: Int) -> String {
        let p = max(0, price)
        guard coin >= p else { return "金币不足，还差 \(p - coin)" }
        coin -= p
        addItem(id, count: 1)
        save()
        return "买入 \(GameData.shared.item(id: id)?.name ?? "物品")，花费 \(p) 金币"
    }

    /// 买蛋：直接扣钱孵化（蛋不进背包）
    func buyEgg(item id: Int, price: Int) -> String {
        let p = max(0, price)
        guard coin >= p else { return "金币不足，还差 \(p - coin)" }
        coin -= p
        let msg = hatch(item: id)
        save()
        return msg + "（花费 \(p) 金币）"
    }

    /// 开蛋：按物品名找同名宠物，进宠物面板
    func hatch(item id: Int) -> String {
        guard let it = GameData.shared.item(id: id) else { return "物品不存在" }
        guard let pet = GameData.shared.pet(forEgg: it.name) else {
            addItem(id, count: 1)
            return "买了 \(it.name)，包里没找到对应宠物，先放进背包"
        }
        if pets.contains(where: { $0.name == pet.name }) { return "已经有 \(pet.name) 了" }
        guard pets.count < 12 else { return "宠物栏已满 12 只" }
        pets.append(pet)
        hatched.append(pet.name)
        save()
        return "孵化出 \(pet.name)（\(pet.grade) 阶），已进宠物面板"
    }

    func addItem(_ id: Int, count: Int = 1) {
        guard count > 0 else { return }
        if let i = bag.firstIndex(where: { $0.id == id }) {
            let maxStack = max(1, GameData.shared.item(id: id)?.stack ?? 1)
            bag[i].count = min(maxStack, bag[i].count + count)
        } else if bag.count < 60 {
            bag.append((id, count))
        }
        save()
    }

    /// 吃药：按品质回血回蓝，扣掉一个
    func usePotion(_ it: ItemInfo) {
        guard let i = bag.firstIndex(where: { $0.id == it.id }) else { return }
        let heal = max(30, hpMax * (6 + it.grade * 4) / 100)
        hp = min(hpMax, hp + heal)
        mp = min(mpMax, mp + heal / 2)
        bag[i].count -= 1
        if bag[i].count <= 0 { bag.remove(at: i) }
        save()
    }

    // MARK: - 存档

    private func load() {
        guard let d = UserDefaults.standard.dictionary(forKey: saveKey) else { return }
        name = d["name"] as? String ?? name
        level = d["level"] as? Int ?? level
        sp = d["sp"] as? Int ?? sp
        hp = d["hp"] as? Int ?? hp
        hpMax = d["hpMax"] as? Int ?? hpMax
        mp = d["mp"] as? Int ?? mp
        mpMax = d["mpMax"] as? Int ?? mpMax
        exp = d["exp"] as? Int ?? exp
        expNext = d["expNext"] as? Int ?? expNext
        coin = d["coin"] as? Int ?? coin
        coupon = d["coupon"] as? Int ?? coupon
        yuanbao = d["yuanbao"] as? Int ?? yuanbao
        if let list = d["defeated"] as? [String] { defeated = Set(list) }
        if let eq = d["equipped"] as? [String: Int] { equipped = eq }
        if let ap = d["activePet"] as? Int { activePetIndex = ap }
        if let hs = d["hatched"] as? [String] { hatched = hs }
        if let list = d["bag"] as? [String] {
            bag = list.compactMap { s in
                let parts = s.split(separator: ":")
                guard parts.count == 2, let id = Int(parts[0]), let c = Int(parts[1]) else { return nil }
                return (id, c)
            }
        }
    }

    func save() {
        let d: [String: Any] = [
            "name": name, "level": level, "sp": sp,
            "hp": hp, "hpMax": hpMax, "mp": mp, "mpMax": mpMax,
            "exp": exp, "expNext": expNext,
            "coin": coin, "coupon": coupon, "yuanbao": yuanbao,
            "defeated": Array(defeated),
            "bag": bag.map { "\($0.id):\($0.count)" },
            "equipped": equipped,
            "activePet": activePetIndex,
            "hatched": hatched,
        ]
        UserDefaults.standard.set(d, forKey: saveKey)
    }

    func markDefeated(_ key: String) {
        defeated.insert(key)
        save()
    }

    func reset() {
        UserDefaults.standard.removeObject(forKey: saveKey)
        defeated = []
        level = 124
        exp = 1240
        expNext = 3200
        coin = 1240
        coupon = 125
        yuanbao = 126
        hpMax = 1860; hp = 1860
        mpMax = 640; mp = 640
        hatched = []
        pets = []
        learned = []
        buildLearned()
        bag = []
        equipped = [:]
        seedBag()
        save()
    }

    // MARK: - 技能升级

    /// 升级技能：返回提示文字；sp 不够或已满级则返回原因
    @discardableResult
    func upgradeSkill(_ index: Int) -> String {
        guard index >= 0, index < learned.count else { return "没有这个技能" }
        let (s, lv) = learned[index]
        if lv >= s.maxLevel { return "\(s.name) 已满级 \(s.maxLevel)" }
        let cost = 5 + lv * 4
        if sp < cost { return "技能点不足，需要 \(cost) 点" }
        sp -= cost
        learned[index] = (s, lv + 1)
        save()
        let next = 5 + (lv + 1) * 4
        return "\(s.name) 提升到 Lv\(lv + 1)" + (lv + 1 >= s.maxLevel ? "（满级）" : "，下级需 \(next) 点")
    }

    /// 技能升级花费
    func skillCost(_ index: Int) -> Int {
        guard index >= 0, index < learned.count else { return 0 }
        return 5 + learned[index].1 * 4
    }

    // MARK: - 派生数据

    private func buildLearned() {
        // 已学 20 个技能：从技能表按 id 均匀取，等级取该技能上限
        let pool = GameData.shared.skills.filter { $0.maxLevel >= 2 && !$0.name.isEmpty }
            .sorted { $0.id < $1.id }
        var out: [(SkillInfo, Int)] = []
        if pool.count > 0 {
            let want = min(20, pool.count)
            let step = max(1, pool.count / want)
            var i = 0
            while out.count < want && i < pool.count {
                let s = pool[i]
                let n = out.count
                let lv = n < 16 ? s.maxLevel : max(1, s.maxLevel - (n - 15) * 2)
                out.append((s, min(lv, level)))
                i += step
            }
        }
        learned = out
    }

    private func buildPets() {
        var seen = Set<String>()
        var out: [PetInfo] = []
        for nm in hatched {
            if let p = GameData.shared.pets.first(where: { $0.name == nm }), !seen.contains(p.name) {
                seen.insert(p.name)
                out.append(p)
            }
        }
        for p in GameData.shared.pets.sorted(by: { $0.grade > $1.grade }) {
            if out.count >= 6 + hatched.count { break }
            if seen.contains(p.name) { continue }
            seen.insert(p.name)
            out.append(p)
        }
        pets = out
    }
}

