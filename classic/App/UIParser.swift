import Foundation
import CoreGraphics

/// `.ui` 二进制控件树解析器（与 com.hz.ui.XmlParse 一一对应）
final class UINode {
    let type: Int
    var attrs = [Int](repeating: 0, count: 21)
    var bounds: CGRect?
    var icon: (set: Int, idx: Int, trans: Int, anchor: Int)?
    var text: String?
    var textColors: [Int] = []
    var lineData: (colors: [Int], set: Int, top: Int, bottom: Int)?
    var colorTable: [Int]?
    var bgColor: [Int]?
    var fgColor: [Int]?
    var barValue: (Int, Int)?
    var pos: CGPoint?
    var size: CGSize?
    var batch: (lib: Int, count: Int, pos: [Int], strings: [String])?
    var children: [UINode] = []

    init(type: Int) {
        self.type = type
        attrs[19] = -1
    }

    /// 深拷贝（GWidget.getClone 的等价物），给 batchAdd 复制行模板用
    func clone() -> UINode {
        let n = UINode(type: type)
        n.attrs = attrs
        n.bounds = bounds
        n.icon = icon
        n.text = text
        n.textColors = textColors
        n.lineData = lineData
        n.colorTable = colorTable
        n.bgColor = bgColor
        n.fgColor = fgColor
        n.barValue = barValue
        n.pos = pos
        n.size = size
        n.batch = batch
        n.children = children.map { $0.clone() }
        return n
    }

    var name: String {
        switch type {
        case 1: return "GIcon"
        case 2: return "GGameIcon"
        case 3: return "GImageNumer"
        case 4: return "GLabel"
        case 5: return "GPixelLabel"
        case 6: return "GScrollBar"
        case 7: return "GGameBar"
        case 8: return "GSpinner"
        case 50: return "GContainer"
        case 51: return "GLinePanel"
        case 52: return "GTextArea"
        case 53: return "GWindow"
        default: return "#\(type)"
        }
    }

    /// 实际绘制矩形：优先 setBounds，其次 pos/size，最后 attrs
    var frame: CGRect {
        var r = bounds ?? CGRect(x: attrs[2], y: attrs[3],
                                 width: max(0, attrs[4]), height: max(0, attrs[5]))
        if let p = pos { r.origin = p }
        if let s = size { r.size = s }
        return r
    }
}

private let isContainer: Set<Int> = [50, 51, 52, 53]
private let isLinePanel: Set<Int> = [51, 52, 53]
private let isTextArea: Set<Int> = [52]
private let isLabel: Set<Int> = [1, 4, 5]
private let isPixelLabel: Set<Int> = [1, 5]

final class UIParser {

    private let bytes: [UInt8]
    private var pos = 0

    init(data: Data) {
        bytes = [UInt8](data)
    }

    private func u8() -> Int {
        let v = Int(bytes[pos]); pos += 1; return v
    }

    private func i8() -> Int {
        let v = Int(bytes[pos]); pos += 1; return v > 127 ? v - 256 : v
    }

    private func i32() -> Int {
        let v = (Int(bytes[pos]) << 24) | (Int(bytes[pos + 1]) << 16) | (Int(bytes[pos + 2]) << 8) | Int(bytes[pos + 3])
        pos += 4
        return v
    }

    private func i16() -> Int {
        let v = (Int(bytes[pos]) << 8) | Int(bytes[pos + 1])
        pos += 2
        return v > 32767 ? v - 65536 : v
    }

    private func utf() -> String {
        let n = (Int(bytes[pos]) << 8) | Int(bytes[pos + 1])
        pos += 2
        let s = String(data: Data(bytes[pos..<(pos + n)]), encoding: .utf8) ?? ""
        pos += n
        return s
    }

    private func intArray() -> [Int] {
        let n = u8()
        var out: [Int] = []
        out.reserveCapacity(n)
        for _ in 0..<n { out.append(i32()) }
        return out
    }

    private func count() -> Int {
        let n = i8()
        return n > 0 ? n : 0
    }

    private func skip(_ n: Int) { pos += n }

    func parseRoot() -> UINode {
        for _ in 0..<count() { _ = parse() }   // 控件库先跳过
        return parse()
    }

    func parseFile() -> (libs: [UINode], root: UINode)? {
        var libs: [UINode] = []
        for _ in 0..<count() { libs.append(parse()) }
        let root = parse()
        UIParser.expandBatch(root, libs: libs)
        return (libs, root)
    }

    /// 还原 GContainer.batchAdd：克隆行模板，套上文字和坐标
    static func expandBatch(_ node: UINode, libs: [UINode]) {
        if let bat = node.batch, bat.lib >= 0, bat.lib < libs.count, bat.count > 0 {
            let tpl = libs[bat.lib]
            for k in 0..<bat.count {
                let c = tpl.clone()
                if k < bat.strings.count, !bat.strings[k].isEmpty {
                    c.text = bat.strings[k]
                }
                if 2 * k + 1 < bat.pos.count {
                    c.pos = CGPoint(x: bat.pos[2 * k], y: bat.pos[2 * k + 1])
                }
                node.children.append(c)
            }
        }
        for c in node.children { expandBatch(c, libs: libs) }
    }

    func parse() -> UINode {
        let node = UINode(type: u8())
        for _ in 0..<count() {
            let idx = i8()
            let v = i32()
            if idx >= 0 && idx < 21 { node.attrs[idx] = v }
        }
        for _ in 0..<count() {
            readMethod(node)
        }
        for _ in 0..<count() {
            node.children.append(parse())
        }
        return node
    }

    private func readMethod(_ n: UINode) {
        let t = n.type
        switch u8() {
        case 0:
            skip(4)
        case 1:
            n.bounds = CGRect(x: i32(), y: i32(), width: i32(), height: i32())
        case 2:
            if isContainer.contains(t) { skip(24) }
        case 3, 36, 37, 42:
            _ = intArray()
        case 4:
            skip(1)
        case 5:
            n.pos = CGPoint(x: i32(), y: i32())
        case 6, 7, 8:
            skip(8)
        case 9:
            n.size = CGSize(width: i32(), height: i32())
        case 11, 12:
            if isLinePanel.contains(t) {
                let colors = intArray()
                let set = i32(), a = i32(), b = i32()
                n.lineData = (colors, set, a, b)
            } else if isLabel.contains(t) {
                n.text = utf()
                n.textColors = [i32(), i32(), i32()]
            }
        case 13, 14:
            if isTextArea.contains(t) {
                _ = intArray(); skip(4); skip(2)
            } else if isLabel.contains(t) {
                _ = intArray(); skip(4); skip(4)
            }
        case 15:
            if t == 1 {
                n.icon = (i32(), i32(), i32(), i32())
            }
        case 16:
            if isLabel.contains(t) { skip(16) }
        case 17:
            if isPixelLabel.contains(t) { skip(1) }
        case 18:
            if isLabel.contains(t) { _ = intArray(); skip(1) }
        case 19:
            if isContainer.contains(t) {
                let lib = i32()
                let cnt = i32()
                let posArr = intArray()
                var strs: [String] = []
                for _ in 0..<count() { strs.append(utf()) }
                _ = intArray()
                n.batch = (lib, cnt, posArr, strs)
            }
        case 21:
            if t == 2 { skip(12) }
        case 22:
            if t == 2 { skip(6) }
        case 23:
            if isLabel.contains(t) { skip(4) }
        case 24, 25:
            if t == 7 {
                let c = [i32(), i32(), i32()]
                if n.bgColor == nil { n.bgColor = c } else { n.fgColor = c }
            }
        case 26:
            if t == 7 { n.barValue = (i32(), i32()) }
        case 27:
            if isTextArea.contains(t) {
                n.text = utf()
                n.textColors = [i32(), i32()]
                skip(1)
            }
        case 28:
            if isTextArea.contains(t) { skip(4) }
        case 29:
            if isContainer.contains(t) { skip(17) }
        case 30:
            if t == 53 { skip(4) }
        case 31:
            if t == 1 { skip(20) }
        case 32:
            if isLinePanel.contains(t) { skip(4) }
        case 33:
            if isLabel.contains(t) || isLinePanel.contains(t) { skip(1) }
        case 34:
            if isTextArea.contains(t) { skip(4) }
        case 35:
            if isLabel.contains(t) { skip(4) }
        case 38, 39:
            if isPixelLabel.contains(t) { _ = intArray() }
        case 40:
            if t == 3 { skip(12) }
        case 41:
            if t == 3 { _ = utf() }
        case 43, 44:
            _ = intArray()
        case 45:
            if t == 8 { skip(16) }
        case 46:
            if t == 7 { skip(12) }
        case 47:
            if isLabel.contains(t) { skip(4) }
        case 48:
            if isLinePanel.contains(t) { skip(1) }
        default:
            break
        }
    }
}