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
}

/// 怪物配置一行（来自 reference305/monsters.json）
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
                               mp: o["mp"] as? Int ?? 0)
            }
        }
        if let data = try? Data(contentsOf: d.appendingPathComponent("monsters.json")),
           let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            monsters = arr.compactMap { o in
                guard let name = o["name"] as? String, !name.isEmpty else { return nil }
                return MonsterInfo(id: o["id"] as? Int ?? 0,
                                   name: name,
                                   level: o["lv"] as? Int ?? 1,
                                   hp: o["hp"] as? Int ?? 100,
                                   mp: o["mp"] as? Int ?? 0,
                                   atkMin: o["atkMin"] as? Int ?? 1,
                                   atkMax: o["atkMax"] as? Int ?? 1,
                                   def: o["def"] as? Int ?? 0,
                                   speed: o["spd"] as? Int ?? 100,
                                   hit: o["hit"] as? Int ?? 60)
            }
        }
        loadNpcs(d)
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
        let base = 8 + (abs(Int(mapID) ?? 1) % 60) * 2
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

    private let saveKey = "wol.save.v1"

    private init() {
        load()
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
        save()
    }

    /// 掉落入包，同类叠加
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
        learned = []
        buildLearned()
        bag = []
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
        for p in GameData.shared.pets.sorted(by: { $0.grade > $1.grade }) {
            if out.count >= 6 { break }
            if seen.contains(p.name) { continue }
            seen.insert(p.name)
            out.append(p)
        }
        pets = out
    }
}

