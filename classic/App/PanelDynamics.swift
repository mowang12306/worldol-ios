import UIKit

/// 面板里的运行时内容：`.ui` 只存静态骨架，列表和格子是代码按数据生成的，这里补上
enum PanelDynamics {

    struct Row {
        let left: String
        let right: String
        let tag: String     // 右侧第二列（品质/类型之类），可为空
    }

    struct ListContent {
        let rect: CGRect            // 320×480 坐标系
        let rowHeight: CGFloat
        let image: UIImage          // 整张列表图，竖向可滚
    }

    /// 面板里留给运行时内容的那块区域（320×480 坐标系，从 .ui 控件树量出来的）
    static func contentRect(uiID: Int, root: UINode) -> CGRect? {
        switch uiID {
        case 32:
            // 技能面板：GWindow [15,70,290,386]
            return CGRect(x: 19, y: 74, width: 282, height: 378)
        case 52:
            // 宠物面板：列表区 [23,225,304,150]，右边被面板裁到 309
            return CGRect(x: 23, y: 229, width: 286, height: 146)
        default:
            return nil
        }
    }

    /// 面板里写死的示例文字要换成人物身上真实的数据，按控件坐标覆盖
    static func override(uiID: Int, x: CGFloat, y: CGFloat, text: String) -> String? {
        let k = (Int(x.rounded()), Int(y.rounded()))
        let p = PlayerModel.shared
        if uiID == 3 {
            switch k {
            case (50, 57): return p.name
            case (50, 82): return "Lv\(p.level) 战士"
            case (210, 167): return "\(p.hp)/\(p.hpMax)"
            case (210, 189): return "\(p.mp)/\(p.mpMax)"
            case (211, 211): return "\(p.exp)/\(p.expNext)"
            default: return nil
            }
        }
        if uiID == 2 {
            // 背包底部的三格货币
            switch k {
            case (33, 458): return "\(p.coin)"
            case (141, 458): return "\(p.coupon)"
            case (241, 458): return "\(p.yuanbao)"
            default: return nil
            }
        }
        if uiID == 32 {
            switch text {
            case "120": return "\(p.sp)"
            case "20": return "\(p.learned.count)"
            default: return nil
            }
        }
        if uiID == 52 {
            // 宠物面板顶上的宠物数据：优先看出战的那只
            guard let pet = p.activePet ?? p.pets.first else { return nil }
            switch text {
            case "朝比奈实久留": return pet.name
            case "124": return "\(pet.level)"
            case "92": return "\(pet.hp)"
            default: return nil
            }
        }
        return nil
    }

    /// 技能面板（32）：已学技能列表
    static func skillRows() -> [Row] {
        PlayerModel.shared.learned.map { (s, lv) in
            Row(left: s.name, right: "Lv \(lv)", tag: typeName(s.type))
        }
    }

    /// 宠物面板（52）：名下宠物，出战的那只标星
    static func petRows() -> [Row] {
        let act = PlayerModel.shared.activePetIndex
        return PlayerModel.shared.pets.enumerated().map { (i, p) in
            Row(left: (i == act ? "★ " : "") + p.name, right: "Lv \(p.level)", tag: p.quality)
        }
    }

    static func rows(for uiID: Int) -> [Row]? {
        switch uiID {
        case 32: return skillRows()
        case 52: return petRows()
        default: return nil
        }
    }

    static func typeName(_ t: Int) -> String {
        switch t {
        case 1: return "攻击"
        case 2: return "辅助"
        case 3: return "被动"
        default: return ""
        }
    }

    static func makeList(uiID: Int, root: UINode) -> ListContent? {
        guard let rows = rows(for: uiID), !rows.isEmpty,
              let rect = contentRect(uiID: uiID, root: root) else { return nil }
        let rowH: CGFloat = uiID == 52 ? 22 : 24
        let h = max(rect.height, rowH * CGFloat(rows.count))
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 2
        fmt.opaque = false
        let r = UIGraphicsImageRenderer(size: CGSize(width: rect.width, height: h), format: fmt)
        let img = r.image { ctx in
            let cg = ctx.cgContext
            let gold = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
            let dim = UIColor(red: 0.72, green: 0.70, blue: 0.64, alpha: 1)
            for (i, row) in rows.enumerated() {
                let y = CGFloat(i) * rowH
                if i % 2 == 1 {
                    UIColor(white: 1, alpha: 0.035).setFill()
                    cg.fill(CGRect(x: 0, y: y, width: rect.width, height: rowH))
                }
                UIColor(white: 1, alpha: 0.07).setFill()
                cg.fill(CGRect(x: 4, y: y + rowH - 0.5, width: rect.width - 8, height: 0.5))

                let nameAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                    .foregroundColor: UIColor(red: 0.90, green: 0.88, blue: 0.82, alpha: 1)
                ]
                (row.left as NSString).draw(at: CGPoint(x: 6, y: y + (rowH - 15) / 2), withAttributes: nameAttrs)

                let valAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11),
                    .foregroundColor: gold
                ]
                let vs = (row.right as NSString).size(withAttributes: valAttrs)
                (row.right as NSString).draw(at: CGPoint(x: rect.width - 8 - vs.width, y: y + (rowH - 14) / 2),
                                            withAttributes: valAttrs)
                if !row.tag.isEmpty {
                    let ts = (row.tag as NSString).size(withAttributes: valAttrs)
                    (row.tag as NSString).draw(at: CGPoint(x: rect.width - 16 - vs.width - ts.width,
                                                           y: y + (rowH - 14) / 2),
                                               withAttributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: dim])
                }
            }
        }
        return ListContent(rect: rect, rowHeight: rowH, image: img)
    }
}