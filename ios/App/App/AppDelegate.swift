import UIKit
import Capacitor
import UserNotifications
import CoreLocation
import WebKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    let locationManager = CLLocationManager()
    /// Marca que o app passou pelo background — usado para decidir se, ao voltar,
    /// precisamos checar se o WKWebView "morreu" (tela azul presa).
    private var wasBackgrounded = false

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Override point for customization after application launch.
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            if granted { DispatchQueue.main.async { application.registerForRemoteNotifications() } }
        }
        self.locationManager.requestWhenInUseAuthorization()
        // Desativa o overscroll elástico (rubber-band) do WKWebView. Sem isso, ao
        // chegar no limite da rolagem o WebView arrasta todo o conteúdo — inclusive
        // a topbar `position: sticky` — dando a impressão de que a barra "desce".
        // Buscamos o WKWebView na hierarquia (independente da API do Capacitor).
        self.disableWebViewBounce()
        return true
    }

    /// Encontra o WKWebView do Capacitor e desliga o bounce vertical/horizontal.
    /// Faz retry curto porque a webView é criada de forma assíncrona no launch.
    private func disableWebViewBounce(attempt: Int = 0) {
        if let webView = Self.findWebView(in: self.window?.rootViewController?.view) {
            webView.scrollView.bounces = false
            webView.scrollView.alwaysBounceVertical = false
            webView.scrollView.alwaysBounceHorizontal = false
            return
        }
        guard attempt < 50 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.disableWebViewBounce(attempt: attempt + 1)
        }
    }

    private static func findWebView(in view: UIView?) -> WKWebView? {
        guard let view = view else { return nil }
        if let webView = view as? WKWebView { return webView }
        for sub in view.subviews {
            if let found = findWebView(in: sub) { return found }
        }
        return nil
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
        self.wasBackgrounded = true
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
        guard self.wasBackgrounded else { return }
        self.wasBackgrounded = false
        self.reloadWebViewIfTerminated()
    }

    /// Ao voltar do background, o iOS pode ter encerrado o processo de conteúdo do
    /// WKWebView para liberar memória — o app reabre numa tela em branco/azul (a cor
    /// de fundo) que fica "presa" porque nada dispara o reload. Aqui sondamos o
    /// WebView: se a URL sumiu ou o JS não responde (processo morto), recarregamos.
    /// Só age quando o WebView está realmente quebrado — resume normal mantém o
    /// estado e a posição de rolagem, sem reload desnecessário.
    private func reloadWebViewIfTerminated() {
        guard let webView = Self.findWebView(in: self.window?.rootViewController?.view) else { return }
        if webView.url == nil {
            webView.reload()
            return
        }
        webView.evaluateJavaScript("document.readyState") { result, error in
            if error != nil || result == nil {
                webView.reload()
            }
        }
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    // MARK: - Push remoto (APNs)

    /// O iOS entrega o device token AQUI, e em nenhum outro lugar. Sem repassar para o
    /// Capacitor, o plugin de push nunca recebe nada: o app pedia a permissão em
    /// `didFinishLaunching`, o usuário concedia, o iOS devolvia o token — e o token
    /// morria no AppDelegate. Era o elo que faltava para o app das lojas receber
    /// notificação (Web Push não existe dentro da WKWebView).
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        NotificationCenter.default.post(name: .capacitorDidRegisterForRemoteNotifications,
                                        object: deviceToken)
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NotificationCenter.default.post(name: .capacitorDidFailToRegisterForRemoteNotifications,
                                        object: error)
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Called when the app was launched with a url. Feel free to add additional processing here,
        // but if you want the App API to support tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

}
