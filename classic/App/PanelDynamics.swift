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

    /// 找到面板里那块"空着的容器"——原版就是在这里运行时塞内容
    static func contentRect(root: UINode) -> CGRect? {
        var best: CGRect?
        var bestArea: CGFloat = 0

        func walk(_ n: UINode, ox: CGFloat, oy: CGFloat) {
            let f = n.frame
            let abs = CGRect(x: ox + f.minX, y: oy + f.minY, width: f.width, height: f.height)
            let isBox = [50, 51, 52, 53].contains(n.type)
            if isBox && n.children.isEmpty {
                let covers = abs.width >= 316 && abs.height >= 460
                if !covers && abs.width >= 200 && abs.height >= 100 {
                    let a = abs.width * abs.height
                    if a > bestArea {
                        bestArea = a
                        best = abs
                    }
                }
            }
            for c in n.children { walk(c, ox: abs.minX, oy: abs.minY) }
        }
        walk(root, ox: 0, oy: 0)
        return best
    }

    /// 技能面板（32）：已学技能列表
    static func skillRows() -> [Row] {
        PlayerModel.shared.learned.map { (s, lv) in
            Row(left: s.name, right: "Lv \(lv)", tag: typeName(s.type))
        }
    }

    /// 宠物面板（52）：名下宠物
    static func petRows() -> [Row] {
        PlayerModel.shared.pets.map { p in
            Row(left: p.name, right: "Lv \(p.level)", tag: p.quality)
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
              let rect = contentRect(root: root) else { return nil }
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
                    (row.tag as NSString).draw(at: CGPoint(x: rect.width - 14 - vs.width - ts.width,
                                                           y: y + (rowH - 14) / 2),
                                               withAttributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: dim])
                }
            }
        }
        return ListContent(rect: rect, rowHeight: rowH, image: img)
    }

    /// 背包面板（2）：空背包格子
    static func drawBagGrid(_ cg: CGContext, rect: CGRect) {
        let cell: CGFloat = 46
        let gap: CGFloat = 2
        let cols = max(1, Int((rect.width - gap) / (cell + gap)))
        let rows = max(1, Int((rect.height - gap) / (cell + gap)))
        let totalW = CGFloat(cols) * cell + CGFloat(cols - 1) * gap
        let x0 = rect.minX + (rect.width - totalW) / 2
        for r in 0..<rows {
            for c in 0..<cols {
                let x = x0 + CGFloat(c) * (cell + gap)
                let y = rect.minY + gap + CGFloat(r) * (cell + gap)
                let box = CGRect(x: x, y: y, width: cell, height: cell)
                UIColor(white: 1, alpha: 0.05).setFill()
                cg.fill(box)
                UIColor(red: 0.55, green: 0.45, blue: 0.28, alpha: 0.45).setStroke()
                cg.setLineWidth(1)
                cg.stroke(box.insetBy(dx: 0.5, dy: 0.5))
            }
        }
    }
}