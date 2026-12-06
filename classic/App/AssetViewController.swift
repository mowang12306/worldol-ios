import UIKit

/// v0.1 资产验证页：把 APK 里 assets/map/1.pd 解出的 645 张原始切片按原尺寸铺成一屏，
/// 用来确认画风与客户端同源。真正的地图布局与 HUD 在下一阶段接。
final class AssetViewController: UIViewController {

    private let scrollView = UIScrollView()
    private let header = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1)

        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.backgroundColor = .clear
        scrollView.bounces = true
        view.addSubview(scrollView)

        buildHeader()
        loadMosaic()
    }

    private func buildHeader() {
        let h: CGFloat = 96
        header.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: h)
        header.autoresizingMask = [.flexibleWidth, .flexibleBottomMargin]
        header.backgroundColor = UIColor(red: 0.12, green: 0.09, blue: 0.06, alpha: 0.96)
        view.addSubview(header)

        let line = UIView(frame: CGRect(x: 0, y: h - 1, width: view.bounds.width, height: 1))
        line.backgroundColor = UIColor(red: 0.85, green: 0.68, blue: 0.31, alpha: 0.9)
        line.autoresizingMask = [.flexibleWidth, .flexibleBottomMargin]
        header.addSubview(line)

        let title = UILabel()
        title.text = "世界OL · 古早版"
        title.textColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        title.font = UIFont.boldSystemFont(ofSize: 22)
        title.frame = CGRect(x: 18, y: 44, width: 260, height: 28)
        header.addSubview(title)

        let sub = UILabel()
        sub.text = "资产验证 v0.1 · 645 张原始地图切片"
        sub.textColor = UIColor(white: 0.62, alpha: 1)
        sub.font = UIFont.systemFont(ofSize: 12)
        sub.frame = CGRect(x: 18, y: 72, width: 320, height: 16)
        header.addSubview(sub)

        scrollView.contentInset = UIEdgeInsets(top: h, left: 0, bottom: 24, right: 0)
    }

    private func loadMosaic() {
        guard let url = Bundle.main.url(forResource: "preview_tiles", withExtension: "png", subdirectory: "Assets"),
              let image = UIImage(contentsOfFile: url.path) else {
            let label = UILabel()
            label.text = "资源未找到：Assets/preview_tiles.png"
            label.textColor = .white
            label.frame = CGRect(x: 16, y: 140, width: view.bounds.width - 32, height: 40)
            scrollView.addSubview(label)
            return
        }

        let imgView = UIImageView(image: image)
        imgView.contentMode = .scaleToFill
        imgView.backgroundColor = .clear
        scrollView.addSubview(imgView)

        let width = view.bounds.width
        let height = image.size.height * (width / image.size.width)
        imgView.frame = CGRect(x: 0, y: 0, width: width, height: height)
        scrollView.contentSize = CGSize(width: width, height: height)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}