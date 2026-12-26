import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let paperColor = UIColor(red: 0.953, green: 0.922, blue: 0.847, alpha: 1.0)
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.backgroundColor = paperColor
        window.rootViewController = ReaderViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        NotificationCenter.default.post(name: NSNotification.Name("QingJianSaveNow"), object: nil)
    }
}
