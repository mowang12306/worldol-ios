import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1)
        let nav = UINavigationController(rootViewController: MapListViewController())
        nav.navigationBar.barStyle = .blackTranslucent
        nav.navigationBar.tintColor = UIColor(red: 0.93, green: 0.80, blue: 0.52, alpha: 1)
        w.rootViewController = nav
        w.makeKeyAndVisible()
        window = w
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        PlayerModel.shared.save()
    }

    func applicationWillTerminate(_ application: UIApplication) {
        PlayerModel.shared.save()
    }
}