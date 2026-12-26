import UIKit
import WebKit

final class ReaderViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var webView: WKWebView!
    private var schemeHandler: LocalSchemeHandler?

    override func viewDidLoad() {
        super.viewDidLoad()
        let paperColor = UIColor(red: 0.953, green: 0.922, blue: 0.847, alpha: 1.0)
        view.backgroundColor = paperColor

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(flushProgressNow),
            name: NSNotification.Name("QingJianSaveNow"),
            object: nil
        )

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let root = WebReaderUnpacker.prepareWebRoot()
            DispatchQueue.main.async {
                self?.setupWebView(webRoot: root)
            }
        }
    }

    private func setupWebView(webRoot: URL?) {
        let paperColor = UIColor(red: 0.953, green: 0.922, blue: 0.847, alpha: 1.0)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore.default()
        config.allowsInlineMediaPlayback = true
        if #available(iOS 14.0, *) {
            config.defaultWebpagePreferences.allowsContentJavaScript = true
        } else {
            config.preferences.javaScriptEnabled = true
        }

        let bridgeJS = """
        window.__QINGJIAN_DESKTOP__ = true;
        window.__QINGJIAN_IOS__ = true;
        document.addEventListener('gesturestart', function (e) { e.preventDefault(); });
        """
        let userScript = WKUserScript(source: bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        config.userContentController.addUserScript(userScript)

        if let root = webRoot {
            let handler = LocalSchemeHandler(rootDirectory: root)
            schemeHandler = handler
            config.setURLSchemeHandler(handler, forURLScheme: "qingjian")
        }

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.isOpaque = false
        webView.backgroundColor = paperColor
        webView.scrollView.backgroundColor = paperColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsBackForwardNavigationGestures = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        view.addSubview(webView)

        if let root = webRoot {
            _ = root
            if let startURL = URL(string: "qingjian://localhost/index.html") {
                webView.load(URLRequest(url: startURL, cachePolicy: .reloadIgnoringLocalCacheData))
            }
        } else {
            let html = "<html><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'></head><body style='font-family:serif;background:#f3ead8;color:#2d2924;padding:36px 24px'><h3>书卷初始化未完成</h3><p>请将应用从后台完全关闭后重新打开再试。</p></body></html>"
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    @objc private func flushProgressNow() {
        let script = "window.dispatchEvent(new Event('pagehide')); try { localStorage.setItem('qj_flush_ts', String(Date.now())); } catch (e) {}"
        webView?.evaluateJavaScript(script, completionHandler: nil)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        additionalSafeAreaInsets = .zero
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: "青简阅读器", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "青简阅读器", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}
