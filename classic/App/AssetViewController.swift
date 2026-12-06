import UIKit

/// v0.2：运行时按 maps305/<id>.json 合成古早版场景。
final class AssetViewController: UIViewController {

    override func loadView() {
        view = MapSceneView(frame: UIScreen.main.bounds)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}
