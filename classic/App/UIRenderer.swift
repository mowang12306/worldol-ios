import UIKit

/// assets/common/<id>.png + <id>.fr 的图集（ImageSet）
final class ImageSetRes {
    let image: UIImage?
    let cg: CGImage?
    /// (碎片 id, x, y, w, h)
    let frags: [(Int, Int, Int, Int, Int)]

    private static var cache: [Int: ImageSetRes] = [:]

    static func get(_ id: Int) -> ImageSetRes? {
        if let c = cache[id] { return c }
        guard let dir = Bundle.main.url(forResource: "common", withExtension: nil, subdirectory: "Assets") else { return nil }
        let png = dir.appendingPathComponent("\(id).png")
        let fr = dir.appendingPathComponent("\(id).fr")
        guard FileManager.default.fileExists(atPath: fr.path) else { return nil }
        let r = ImageSetRes(png: png, fr: fr)
        cache[id] = r
        return r
    }

    private init(png: URL, fr: URL) {
        image = UIImage(contentsOfFile: png.path)
        cg = image?.cgImage
        var out: [(Int, Int, Int, Int, Int)] = []
        if let d = try? Data(contentsOf: fr) {
            let b = [UInt8](d)
            if b.count > 0 {
                let n = Int(b[0])
                if n > 0 && b.count == 1 + n * 9 {
                    for i in 0..<n {
                        let o = 1 + i * 9
                        let pid = Int(Int8(bitPattern: b[o]))
                        let x = Int(Int16(bitPattern: UInt16(b[o + 1]) << 8 | UInt16(b[o + 2])))
                        let y = Int(Int16(bitPattern: UInt16(b[o + 3]) << 8 | UInt16(b[o + 4])))
                        let w = Int(Int16(bitPattern: UInt16(b[o + 5]) << 8 | UInt16(b[o + 6])))
                        let h = Int(Int16(bitPattern: UInt16(b[o + 7]) << 8 | UInt16(b[o + 8])))
                        out.append((pid, x, y, w, h))
                    }
                } else if n > 0 && b.count == 1 + n * 5 {
                    for i in 0..<n {
                        let o = 1 + i * 5
                        out.append((Int(Int8(bitPattern: b[o])), Int(Int8(bitPattern: b[o + 1])),
                                    Int(Int8(bitPattern: b[o + 2])), Int(Int8(bitPattern: b[o + 3])),
                                    Int(Int8(bitPattern: b[o + 4]))))
                    }
                }
            }
        }
        frags = out
    }

    func frame(_ idx: Int) -> CGImage? {
        guard let cg = cg, idx >= 0, idx < frags.count else { return nil }
        let (_, x, y, w, h) = frags[idx]
        guard w > 0, h > 0 else { return nil }
        return cg.cropping(to: CGRect(x: x, y: y, width: w, height: h))
    }
}

/// 渲染结果：底图 + 需要单独滚动的列表
struct UIRenderResult {
    let image: UIImage
    let lists: [PanelDynamics.ListContent]
    /// 空图标格子的位置（背包等面板用它填物品图标）
    var slots: [CGRect] = []
}

/// 单次绘制的状态：同一位置重复的标签只画第一个（页签切换会共用坐标）
final class RenderState {
    var labelRects: [CGRect] = []
    var slots: [CGRect] = []
    func claim(_ r: CGRect) -> Bool {
        for u in labelRects where abs(u.minX - r.minX) < 0.5 && abs(u.minY - r.minY) < 0.5
            && abs(u.width - r.width) < 2 && abs(u.height - r.height) < 2 {
            return false
        }
        labelRects.append(r)
        return true
    }
}

/// 把 .ui 控件树画成一张图（对应 GameView.drawFrameBox / drawBoxCorner / GIcon.paint）
enum UIRenderer {

    static let screen = CGSize(width: 320, height: 480)

    static func render(uiID: Int) -> UIRenderResult? {
        guard let dir = Bundle.main.url(forResource: "ui", withExtension: nil, subdirectory: "Assets"),
              let data = try? Data(contentsOf: dir.appendingPathComponent("\(uiID).ui")),
              let parsed = UIParser(data: data).parseFile() else { return nil }
        let root = parsed.root
        let state = RenderState()

        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 2
        fmt.opaque = true
        let r = UIGraphicsImageRenderer(size: screen, format: fmt)
        let img = r.image { ctx in
            UIColor(red: 0.10, green: 0.09, blue: 0.08, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: screen))
            draw(node: root, uiID: uiID, ox: 0, oy: 0, in: ctx.cgContext, state: state)
        }
        var lists: [PanelDynamics.ListContent] = []
        if let l = PanelDynamics.makeList(uiID: uiID, root: root) { lists.append(l) }
        return UIRenderResult(image: img, lists: lists, slots: state.slots)
    }

    private static func color(_ v: Int, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 255) / 255,
                green: CGFloat((v >> 8) & 255) / 255,
                blue: CGFloat(v & 255) / 255,
                alpha: alpha)
    }

    /// MIDP anchor 位：1=HCENTER 8=RIGHT 2=VCENTER 32=BOTTOM
    private static func origin(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                               tw: CGFloat, th: CGFloat, anchor: Int) -> CGPoint {
        var px = x, py = y
        if anchor & 1 != 0 { px = x + w / 2 - tw / 2 }
        else if anchor & 8 != 0 { px = x + w - tw }
        if anchor & 2 != 0 { py = y + h / 2 - th / 2 }
        else if anchor & 32 != 0 { py = y + h - th }
        return CGPoint(x: px, y: py)
    }

    private static func blit(_ cg: CGContext, _ img: CGImage, x: CGFloat, y: CGFloat,
                             w: CGFloat, h: CGFloat, anchor: Int) {
        let p = origin(x: x, y: y, w: w, h: h,
                       tw: CGFloat(img.width), th: CGFloat(img.height), anchor: anchor)
        cg.draw(img, in: CGRect(x: p.x, y: p.y, width: CGFloat(img.width), height: CGFloat(img.height)))
    }

    private static func drawBox(_ cg: CGContext, rect: CGRect, colors: [Int]) {
        guard !colors.isEmpty, rect.width > 0, rect.height > 0 else { return }
        var x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        var band = false
        var k = 1
        while k < colors.count {
            let c = colors[k]
            if c < 0 {
                x += 2; y += 2; w -= 4; h -= 4
                band = true
                break
            }
            color(c).setFill()
            cg.fill(CGRect(x: x, y: y, width: w, height: h))
            x += 1; y += 1; w -= 2; h -= 2
            k += 1
        }
        if colors[0] != -1 {
            color(colors[0]).setFill()
            cg.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        guard band, colors.count >= 5 else { return }

        // colors = [内底色, -图集id, 上角帧, 侧边帧, 上横条帧, 下角帧, 中段帧, 下横条帧]
        let setID = -colors[1]
        let topCorner = colors[2], side = colors[3], topBand = colors[4]
        var botCorner = topCorner, mid = side, botBand = topBand
        if colors.count >= 8 {
            botCorner = colors[5]; mid = colors[6]; botBand = colors[7]
        }
        guard let set = ImageSetRes.get(setID) else { return }
        let x0 = x, y0 = y, x1 = x + w, y1 = y + h

        if let t = set.frame(topBand) {
            var xx = x0 + 8
            while xx < x1 - 8 {
                cg.draw(t, in: CGRect(x: xx, y: y0, width: CGFloat(t.width), height: CGFloat(t.height)))
                xx += CGFloat(max(1, t.width))
            }
        }
        if let b = set.frame(botBand) {
            var xx = x0 + 8
            while xx < x1 - 8 {
                cg.draw(b, in: CGRect(x: xx, y: y1 - CGFloat(b.height),
                                      width: CGFloat(b.width), height: CGFloat(b.height)))
                xx += CGFloat(max(1, b.width))
            }
        }
        if let s = set.frame(side) {
            let m = mid >= 0 ? set.frame(mid) : nil
            var yy = y0 + 8
            let cy = y0 + h / 2
            var doneMid = false
            while yy < y1 - 8 {
                var f = s
                if !doneMid, yy >= cy, let mm = m {
                    f = mm
                    doneMid = true
                }
                let fh = CGFloat(max(1, f.height))
                cg.draw(f, in: CGRect(x: x0, y: yy, width: CGFloat(f.width), height: fh))
                cg.draw(f, in: CGRect(x: x1 - CGFloat(f.width), y: yy, width: CGFloat(f.width), height: fh))
                yy += fh
            }
        }
        if let t = set.frame(topCorner) {
            let tw = CGFloat(t.width), th = CGFloat(t.height)
            cg.draw(t, in: CGRect(x: x0, y: y0, width: tw, height: th))
            cg.saveGState()
            cg.translateBy(x: x1, y: y0)
            cg.scaleBy(x: -1, y: 1)
            cg.draw(t, in: CGRect(x: 0, y: 0, width: tw, height: th))
            cg.restoreGState()
        }
        if let b = set.frame(botCorner) {
            let bw = CGFloat(b.width), bh = CGFloat(b.height)
            cg.saveGState()
            cg.translateBy(x: x0, y: y1)
            cg.scaleBy(x: 1, y: -1)
            cg.draw(b, in: CGRect(x: 0, y: 0, width: bw, height: bh))
            cg.restoreGState()
            cg.saveGState()
            cg.translateBy(x: x1, y: y1)
            cg.scaleBy(x: -1, y: -1)
            cg.draw(b, in: CGRect(x: 0, y: 0, width: bw, height: bh))
            cg.restoreGState()
        }
    }

    static func draw(node: UINode, uiID: Int, ox: CGFloat, oy: CGFloat, in cg: CGContext, state: RenderState) {
        let f = node.frame
        let ax = ox + f.minX, ay = oy + f.minY
        let rect = CGRect(x: ax, y: ay, width: f.width, height: f.height)

        switch node.type {
        case 50, 51, 52, 53:
            if let ld = node.lineData {
                drawBox(cg, rect: rect, colors: ld.colors)
            } else if let ct = node.colorTable {
                drawBox(cg, rect: rect, colors: ct)
            }
        case 7:
            if let bg = node.bgColor {
                color(bg[0]).setFill()
                cg.fill(rect)
            }
            if let fg = node.fgColor, let v = node.barValue, v.1 > 0 {
                let ratio = min(1.0, CGFloat(v.0) / CGFloat(v.1))
                color(fg[0]).setFill()
                cg.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width * ratio, height: rect.height))
            }
        case 1:
            if node.icon == nil, rect.width > 8, rect.height > 8 {
                state.slots.append(rect)
            }
            if let ic = node.icon, let set = ImageSetRes.get(ic.set), let img = set.frame(ic.idx) {
                let cx = ax + rect.width / 2 + CGFloat(node.attrs[17])
                let cy = ay + ((ic.anchor & 2) != 0 ? rect.height / 2 : 0) + CGFloat(node.attrs[18])
                let p = origin(x: cx, y: cy, w: 0, h: 0,
                               tw: CGFloat(img.width), th: CGFloat(img.height), anchor: ic.anchor)
                cg.draw(img, in: CGRect(x: p.x, y: p.y, width: CGFloat(img.width), height: CGFloat(img.height)))
            }
        default:
            break
        }

        if (node.type == 4 || node.type == 5), let text = node.text, !text.isEmpty {
            if state.claim(rect) {
                let shown = PanelDynamics.override(uiID: uiID, x: ax, y: ay, text: text) ?? text
                let col = node.textColors.isEmpty ? UIColor.white : color(node.textColors[0])
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12),
                    .foregroundColor: col
                ]
                let size = (shown as NSString).size(withAttributes: attrs)
                (shown as NSString).draw(at: CGPoint(x: ax + (rect.width - size.width) / 2,
                                                     y: ay + (rect.height - size.height) / 2),
                                         withAttributes: attrs)
            }
        }

        for c in node.children {
            draw(node: c, uiID: uiID, ox: ax, oy: ay, in: cg, state: state)
        }
    }
}

