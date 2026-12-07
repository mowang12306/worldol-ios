import UIKit

/// 商店：包内全部真实货架（杂货/装备/补给/宠物蛋/配方材料），金币结算；蛋直接孵化
final class ShopViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let table = UITableView(frame: .zero, style: .plain)
    private let tabBar = UIScrollView()
    private var tabButtons: [UIButton] = []
    private let coinLabel = UILabel()
    private let tipLabel = UILabel()
    private var shops: [ShopInfo] = []
    private var index: Int = 0

    private var current: ShopInfo? { index < shops.count ? shops[index] : nil }

    convenience init(shops: [ShopInfo], defaultId: Int) {
        self.init(nibName: nil, bundle: nil)
        self.shops = shops
        if let i = shops.firstIndex(where: { $0.id == defaultId }) {
            index = i
        } else if !shops.isEmpty {
            index = 0
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.09, green: 0.07, blue: 0.05, alpha: 1)

        let bar = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 54))
        bar.backgroundColor = UIColor(red: 0.24, green: 0.16, blue: 0.09, alpha: 1)
        bar.autoresizingMask = [.flexibleWidth]
        view.addSubview(bar)

        let title = UILabel(frame: CGRect(x: 14, y: 16, width: 160, height: 24))
        title.text = "商店"
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = UIColor(red: 0.96, green: 0.87, blue: 0.6, alpha: 1)
        bar.addSubview(title)

        coinLabel.frame = CGRect(x: view.bounds.width - 150, y: 18, width: 86, height: 20)
        coinLabel.textAlignment = .right
        coinLabel.font = .systemFont(ofSize: 13)
        coinLabel.textColor = UIColor(red: 0.95, green: 0.82, blue: 0.4, alpha: 1)
        coinLabel.autoresizingMask = [.flexibleLeftMargin]
        bar.addSubview(coinLabel)

        let close = UIButton(type: .system)
        close.frame = CGRect(x: view.bounds.width - 54, y: 14, width: 44, height: 26)
        close.setTitle("关闭", for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 14)
        close.setTitleColor(UIColor(red: 0.95, green: 0.85, blue: 0.65, alpha: 1), for: .normal)
        close.autoresizingMask = [.flexibleLeftMargin]
        close.addTarget(self, action: #selector(closeTap), for: .touchUpInside)
        bar.addSubview(close)

        // 货架切换条：每个商店一个按钮
        tabBar.frame = CGRect(x: 0, y: 54, width: view.bounds.width, height: 38)
        tabBar.backgroundColor = UIColor(red: 0.16, green: 0.11, blue: 0.07, alpha: 1)
        tabBar.showsHorizontalScrollIndicator = false
        tabBar.autoresizingMask = [.flexibleWidth, .flexibleBottomMargin]
        view.addSubview(tabBar)
        layoutTabs()

        table.frame = CGRect(x: 0, y: 92, width: view.bounds.width, height: view.bounds.height - 118)
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.backgroundColor = .clear
        table.separatorColor = UIColor(white: 1, alpha: 0.08)
        table.dataSource = self
        table.delegate = self
        table.register(ShopCell.self, forCellReuseIdentifier: "row")
        view.addSubview(table)

        tipLabel.frame = CGRect(x: 12, y: view.bounds.height - 26, width: view.bounds.width - 24, height: 20)
        tipLabel.font = .systemFont(ofSize: 12)
        tipLabel.textColor = UIColor(red: 0.6, green: 0.85, blue: 0.6, alpha: 1)
        tipLabel.autoresizingMask = [.flexibleTopMargin, .flexibleWidth]
        view.addSubview(tipLabel)

        refreshCoin()
    }

    private func layoutTabs() {
        tabButtons.forEach { $0.removeFromSuperview() }
        tabButtons.removeAll()
        var x: CGFloat = 10
        for (i, s) in shops.enumerated() {
            let label = s.name.components(separatedBy: "/").last ?? s.name
            let w = max(84, CGFloat(label.count) * 13 + 24)
            let b = UIButton(type: .custom)
            b.frame = CGRect(x: x, y: 7, width: w, height: 24)
            b.setTitle(label, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 12)
            b.setTitleColor(i == index ? UIColor(red: 0.98, green: 0.9, blue: 0.66, alpha: 1) : UIColor(white: 0.75, alpha: 1), for: .normal)
            b.layer.borderColor = UIColor(red: 0.68, green: 0.55, blue: 0.3, alpha: 1).cgColor
            b.layer.borderWidth = 1
            b.layer.cornerRadius = 4
            b.backgroundColor = i == index ? UIColor(white: 0.25, alpha: 1) : .clear
            b.tag = i
            b.addTarget(self, action: #selector(tabTap(_:)), for: .touchUpInside)
            tabBar.addSubview(b)
            tabButtons.append(b)
            x += w + 8
        }
        tabBar.contentSize = CGSize(width: x, height: 38)
    }

    @objc private func tabTap(_ b: UIButton) {
        index = b.tag
        layoutTabs()
        table.reloadData()
    }

    private func refreshCoin() {
        coinLabel.text = "金币 \(PlayerModel.shared.coin)"
    }

    @objc private func closeTap() {
        dismiss(animated: true)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        current?.rows.count ?? 0
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { 56 }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath) as! ShopCell
        guard let r = current?.rows[indexPath.row] else { return cell }
        let it = GameData.shared.item(id: r.item)
        cell.icon.image = it.flatMap { ImageSetRes.get($0.icon)?.frame(0) }.map { UIImage(cgImage: $0) }
        cell.name.text = it?.name ?? "物品 \(r.item)"
        cell.price.text = r.price > 0 ? "\(r.price) 金币" : "免费"
        cell.onBuy = { [weak self] in
            let nm = it?.name ?? ""
            let isEgg = nm.contains("宠物蛋") || nm.contains("新手宠物")
            let msg = isEgg ? PlayerModel.shared.buyEgg(item: r.item, price: r.price)
                            : PlayerModel.shared.buy(item: r.item, price: r.price)
            self?.tipLabel.text = msg
            self?.refreshCoin()
        }
        return cell
    }
}

private final class ShopCell: UITableViewCell {
    let icon = UIImageView()
    let name = UILabel()
    let price = UILabel()
    let buy = UIButton(type: .system)
    var onBuy: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        icon.frame = CGRect(x: 12, y: 8, width: 40, height: 40)
        icon.contentMode = .scaleAspectFit
        contentView.addSubview(icon)

        name.frame = CGRect(x: 62, y: 8, width: 150, height: 20)
        name.font = .systemFont(ofSize: 14)
        name.textColor = UIColor(red: 0.93, green: 0.88, blue: 0.72, alpha: 1)
        contentView.addSubview(name)

        price.frame = CGRect(x: 62, y: 30, width: 150, height: 18)
        price.font = .systemFont(ofSize: 12)
        price.textColor = UIColor(red: 0.85, green: 0.72, blue: 0.38, alpha: 1)
        contentView.addSubview(price)

        buy.frame = CGRect(x: contentView.bounds.width - 76, y: 14, width: 64, height: 28)
        buy.autoresizingMask = [.flexibleLeftMargin]
        buy.setTitle("购买", for: .normal)
        buy.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        buy.setTitleColor(UIColor(red: 0.98, green: 0.9, blue: 0.66, alpha: 1), for: .normal)
        buy.layer.borderColor = UIColor(red: 0.72, green: 0.58, blue: 0.3, alpha: 1).cgColor
        buy.layer.borderWidth = 1
        buy.layer.cornerRadius = 5
        buy.addTarget(self, action: #selector(buyTap), for: .touchUpInside)
        contentView.addSubview(buy)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        buy.frame = CGRect(x: contentView.bounds.width - 76, y: 14, width: 64, height: 28)
        name.frame = CGRect(x: 62, y: 8, width: contentView.bounds.width - 150, height: 20)
        price.frame = CGRect(x: 62, y: 30, width: contentView.bounds.width - 150, height: 18)
    }

    @objc private func buyTap() { onBuy?() }
}