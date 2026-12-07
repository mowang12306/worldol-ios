import UIKit

/// 技能特效：包内 `npclabel/` 里其实是各种特效图（火焰／冰锥／星光／紫电／风刃），
/// 逐个看过之后挑了一批干净的，按类型给战斗界面用；每张图播一次（放大＋淡出）
final class SkillEffect {

    static let shared = SkillEffect()

    enum Kind: String, CaseIterable {
        case slash   // 风刃、地刺
        case fire    // 火焰、爆炸
        case ice     // 冰锥、寒气
        case star    // 星尘、光环
        case magic   // 紫电、法阵
    }

    /// 手工从 315 张里挑的，编号对应 Assets/npclabel/simple_<编号>.png
    private static let table: [Kind: [Int]] = [
        .fire:  [15100, 15188, 15197, 15219, 15220, 15221, 15224, 15227, 15298],
        .ice:   [15097, 15138, 15179, 15200, 15206, 15215, 15216, 15217, 15226, 15304, 15306, 15338, 15343],
        .star:  [15181, 15184, 15191, 15202, 15203, 15222, 15225, 15247, 15330, 15332],
        .magic: [15060, 15194, 15195, 15198, 15241, 15331, 15348],
        .slash: [15146, 15125, 15207, 15248, 15313],
    ]

    private var cache: [Kind: [UIImage]] = [:]
    private let lock = NSLock()

    /// 技能名 → 特效类型
    static func kind(forSkill name: String) -> Kind {
        if name.contains("火") || name.contains("炎") || name.contains("爆") || name.contains("焰") { return .fire }
        if name.contains("冰") || name.contains("寒") || name.contains("霜") || name.contains("雪") { return .ice }
        if name.contains("雷") || name.contains("电") || name.contains("光") || name.contains("圣") { return .star }
        if name.contains("剑") || name.contains("斩") || name.contains("刺") ||
            name.contains("爪") || name.contains("刀") || name.contains("击") { return .slash }
        return .magic
    }

    /// 随机取一张该类型的特效图
    func image(_ kind: Kind) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        if cache[kind] == nil {
            var out: [UIImage] = []
            for id in (SkillEffect.table[kind] ?? []) {
                let name = "simple_\(id)"
                guard let u = Bundle.main.url(forResource: name, withExtension: "png",
                                              subdirectory: "Assets/npclabel"),
                      let img = UIImage(contentsOfFile: u.path) else { continue }
                out.append(img)
            }
            cache[kind] = out
        }
        let list = cache[kind] ?? []
        return list.isEmpty ? nil : list[Int.random(in: 0..<list.count)]
    }
}