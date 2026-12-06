import UIKit

/// 地图场景视图：按 maps305/<id>.json 的 layers/obj 记录，用 tiles/<id>.png 运行时合成。
/// 数据与资源都来自古早版 APK，不是重绘。
final class MapSceneView: UIView {

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let hud = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1)

        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.maximumZoomScale = 2.0
        scrollView.minimumZoomScale = 0.5
        scrollView.bouncesZoom = true
        scrollView.delegate = self
        addSubview(scrollView)

        imageView.contentMode = .scaleAspectFit
        scrollView.addSubview(imageView)

        hud.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        hud.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        hud.numberOfLines = 2
        hud.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.9)
        addSubview(hud)

        if let img = MapRenderer.render(mapID: "100") {
            imageView.image = img
            imageView.frame = CGRect(origin: .zero, size: img.size)
            scrollView.contentSize = img.size
            hud.text = "  地图 100 · \(Int(img.size.width))×\(Int(img.size.height)) · 运行时合成"
            setNeedsLayout()
        } else {
            hud.text = "  地图资源缺失"
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        hud.frame = CGRect(x: 0, y: safeAreaInsets.top, width: bounds.width, height: 34)
        scrollView.contentInset = UIEdgeInsets(top: safeAreaInsets.top + 34, left: 0, bottom: safeAreaInsets.bottom, right: 0)
        if let img = imageView.image, scrollView.zoomScale == 1.0, scrollView.contentOffset == .zero {
            let scale = bounds.width / img.size.width
            scrollView.minimumZoomScale = scale
            scrollView.zoomScale = scale
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

extension MapSceneView: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
}

enum MapRenderer {

    static func render(mapID: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: mapID, withExtension: "json", subdirectory: "Assets/maps"),
              let data = try? Data(contentsOf: url),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }

        let mW = (root["mW"] as? Int) ?? 720
        let mH = (root["mH"] as? Int) ?? 960
        let size = CGSize(width: mW, height: mH)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        var cache: [String: UIImage] = [:]
        var drawn = 0

        func tile(_ raw: String) -> UIImage? {
            let key = raw.split(separator: "_").first.map(String.init) ?? raw
            if let c = cache[key] { return c }
            guard let u = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "Assets/tiles"),
                  let img = UIImage(contentsOfFile: u.path) else { return nil }
            cache[key] = img
            return img
        }

        let image = renderer.image { ctx in
            UIColor(red: 0.15, green: 0.20, blue: 0.15, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext

            if let layers = root["layers"] as? [[String: Any]] {
                for layer in layers {
                    guard let objs = layer["obj"] as? [[Any]] else { continue }
                    for o in objs {
                        guard o.count >= 6 else { continue }
                        let id = String(describing: o[1])
                        guard let x = num(o[2]), let y = num(o[3]),
                              let w = num(o[4]), let h = num(o[5]) else { continue }
                        guard let img = tile(id) else { continue }
                        let flip = o.count > 6 ? (num(o[6]) ?? 0) : 0
                        let rect = CGRect(x: x, y: y, width: w, height: h)
                        if flip == 2 {
                            cg.saveGState()
                            cg.translateBy(x: rect.minX + rect.width, y: rect.minY)
                            cg.scaleBy(x: -1, y: 1)
                            img.draw(in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
                            cg.restoreGState()
                        } else {
                            img.draw(in: rect)
                        }
                        drawn += 1
                    }
                }
            }
        }
        print("map \(mapID): \(drawn) objects, \(cache.count) tiles")
        return image
    }

    private static func num(_ v: Any) -> CGFloat? {
        if let i = v as? Int { return CGFloat(i) }
        if let d = v as? Double { return CGFloat(d) }
        if let s = v as? String { return CGFloat(Double(s) ?? 0) }
        return nil
    }
}