import UIKit

/// 古早版精灵：解析 assets/ani/ani2 下的 sprite_<id>.spr + <id>.fr + <id>.png，
/// 逐帧合成人物/怪物图像。格式全部来自反编译客户端 GameSprite / Frame / FragmentFile。
struct SpriteModel {

    struct Part {
        let fragFile: Int   // 对应 fragmentFile 下标
        let fragPid: Int    // 碎片表内的 id
        let dx: Int
        let dy: Int
        let transform: Int
    }

    struct Anim {
        let id: Int
        let frameIds: [Int]
        let durations: [Int]
        let moving: Bool
    }

    let spriteID: String
    private let fragIDs: [Int]
    private let frames: [[Part]]
    private let anims: [Anim]
    private let tables: [Int: [Int: CGRect]]
    private let atlases: [Int: UIImage]

    private init(spriteID: String, fragIDs: [Int], frames: [[Part]], anims: [Anim],
                 tables: [Int: [Int: CGRect]], atlases: [Int: UIImage]) {
        self.spriteID = spriteID
        self.fragIDs = fragIDs
        self.frames = frames
        self.anims = anims
        self.tables = tables
        self.atlases = atlases
    }

    var frameCount: Int { frames.count }
    var animIDs: [Int] { anims.map { $0.id } }

    static func load(id: String) -> SpriteModel? {
        guard let dir = Bundle.main.url(forResource: "ani2", withExtension: nil, subdirectory: "Assets"),
              let sprData = try? Data(contentsOf: dir.appendingPathComponent("sprite_\(id).spr")) else { return nil }

        var r = Reader(sprData)
        let nFrag = Int(r.i8())
        guard nFrag > 0 else { return nil }
        var fragIDs: [Int] = []
        for _ in 0..<nFrag {
            _ = r.i8()                  // 帧里引用的索引字节
            fragIDs.append(Int(r.u16()))
        }

        let nFrame = Int(r.i8())
        var frames: [[Part]] = []
        for _ in 0..<max(0, nFrame) {
            let n = Int(r.i8())
            var parts: [Part] = []
            for _ in 0..<max(0, n) {
                let ff = Int(r.i8())
                let pid = Int(r.i8())
                let dx = Int(r.i8())
                let dy = Int(r.i8())
                let tr = Int(r.i8())
                parts.append(Part(fragFile: ff, fragPid: pid, dx: dx, dy: dy, transform: tr))
            }
            frames.append(parts)
        }

        let nAnim = Int(r.i8())
        var anims: [Anim] = []
        for _ in 0..<max(0, nAnim) {
            let count = Int(r.i8())
            let move = Int(r.i8())
            let animID = Int(r.i8())
            _ = r.i8()                  // checkID
            var ids: [Int] = []
            var durs: [Int] = []
            for _ in 0..<max(0, count) {
                ids.append(Int(r.i8()))
                durs.append(Int(r.i8()))
                if move == 16 { _ = r.i8(); _ = r.i8() }
            }
            anims.append(Anim(id: animID, frameIds: ids, durations: durs, moving: move == 16))
        }

        var tables: [Int: [Int: CGRect]] = [:]
        var atlases: [Int: UIImage] = [:]
        for fid in fragIDs {
            guard let fr = try? Data(contentsOf: dir.appendingPathComponent("\(fid).fr")) else { continue }
            var t = Reader(fr)
            let count = Int(t.i8())
            var map: [Int: CGRect] = [:]
            for _ in 0..<max(0, count) {
                let pid = Int(t.i8())
                let x = Int(t.i8())
                let y = Int(t.i8())
                let w = Int(t.i8())
                let h = Int(t.i8())
                map[pid] = CGRect(x: x, y: y, width: w, height: h)
            }
            tables[fid] = map
            if let img = UIImage(contentsOfFile: dir.appendingPathComponent("\(fid).png").path) {
                atlases[fid] = img
            }
        }

        return SpriteModel(spriteID: id, fragIDs: fragIDs, frames: frames,
                           anims: anims, tables: tables, atlases: atlases)
    }

    func anim(id: Int) -> Anim? {
        anims.first { $0.id == id } ?? anims.first
    }

    /// 返回合成后的帧图，以及脚底原点相对图片左上角的偏移。
    func render(frame index: Int) -> (image: UIImage, anchor: CGPoint)? {
        guard index >= 0, index < frames.count else { return nil }
        let parts = frames[index]

        struct Piece { let src: CGRect; let fid: Int; let dx: Int; let dy: Int }
        var pieces: [Piece] = []
        var minX = 0, minY = 0, maxX = 0, maxY = 0
        var first = true

        for p in parts {
            guard p.fragFile >= 0, p.fragFile < fragIDs.count else { continue }
            let fid = fragIDs[p.fragFile]
            guard let rect = tables[fid]?[p.fragPid], rect.width > 0, rect.height > 0,
                  let atlas = atlases[fid] else { continue }
            let src = rect.intersection(CGRect(origin: .zero, size: atlas.size))
            guard src.width > 0, src.height > 0 else { continue }
            let x0 = p.dx - Int(src.width) / 2
            let y0 = p.dy - Int(src.height) / 2
            if first {
                minX = x0; minY = y0; maxX = x0 + Int(src.width); maxY = y0 + Int(src.height)
                first = false
            } else {
                minX = min(minX, x0); minY = min(minY, y0)
                maxX = max(maxX, x0 + Int(src.width)); maxY = max(maxY, y0 + Int(src.height))
            }
            pieces.append(Piece(src: src, fid: fid, dx: p.dx, dy: p.dy))
        }

        guard !first else { return nil }
        let w = maxX - minX, h = maxY - minY
        guard w > 0, h > 0 else { return nil }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)

        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            for piece in pieces {
                guard let atlas = atlases[piece.fid],
                      let cgImg = atlas.cgImage?.cropping(to: piece.src) else { continue }
                let dst = CGRect(x: CGFloat(piece.dx) - piece.src.width / 2 - CGFloat(minX),
                                 y: CGFloat(piece.dy) - piece.src.height / 2 - CGFloat(minY),
                                 width: piece.src.width,
                                 height: piece.src.height)
                cg.draw(cgImg, in: dst)
            }
        }
        return (image, CGPoint(x: -minX, y: -minY))
    }
}

/// 大端读取器
struct Reader {
    private let bytes: [UInt8]
    private var offset = 0
    init(_ data: Data) { bytes = [UInt8](data) }
    mutating func i8() -> Int8 { defer { offset += 1 }; return Int8(bitPattern: bytes[offset]) }
    mutating func u16() -> UInt16 {
        let v = (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
        offset += 2
        return v
    }
}