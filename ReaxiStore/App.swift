import SwiftUI
import UIKit
import WebKit

// غيّر هذا الرابط إلى رابط موقعك المباشر (مثلاً https://reaxi-ipa.cyou/app)
// إذا تعذّر الوصول للرابط أو كان غير متصل، يفتح التطبيق نسخة reaxi-store-app.html المدمجة تلقائياً
private let STORE_URL_STRING = "https://reaxi-ipa.cyou/app"

@main
struct ReaxiStoreApp: App {
    var body: some Scene {
        WindowGroup {
            ReaxiWebViewContainer()
                .ignoresSafeArea()
                .background(Color.black)
                .preferredColorScheme(.dark)
        }
    }
}

struct ReaxiWebViewContainer: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WebViewController {
        WebViewController()
    }

    func updateUIViewController(_ uiViewController: WebViewController, context: Context) {}
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    private var webView: WKWebView!
    private var refreshControl = UIRefreshControl()
    private var didFallbackToLocal = false

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.backgroundColor = .black
        webView.isOpaque = false
        webView.scrollView.backgroundColor = .black
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        view.addSubview(webView)

        refreshControl.tintColor = UIColor(red: 0.17, green: 1.0, blue: 0.48, alpha: 1.0)
        refreshControl.addTarget(self, action: #selector(reloadPage), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        loadStore()
    }

    @objc private func reloadPage() {
        if webView.url == nil || didFallbackToLocal {
            didFallbackToLocal = false
            loadStore()
        } else {
            webView.reload()
        }
    }

    private func loadStore() {
        if let url = URL(string: STORE_URL_STRING) {
            let req = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 15)
            webView.load(req)
        } else {
            loadLocalFallback()
        }
    }

    private func loadLocalFallback() {
        guard !didFallbackToLocal else { return }
        didFallbackToLocal = true
        if let local = Bundle.main.url(forResource: "reaxi-store-app", withExtension: "html") {
            webView.loadFileURL(local, allowingReadAccessTo: local.deletingLastPathComponent())
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshControl.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        refreshControl.endRefreshing()
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code != NSURLErrorCancelled {
            loadLocalFallback()
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = (url.scheme ?? "").lowercased()
        let pathLower = url.path.lowercased()

        // روابط التثبيت المباشر (OTA itms-services) أو تيليجرام أو AltStore/Feather/ESign
        if ["itms-services", "tg", "altstore", "sidestore", "feather", "esign", "mailto", "tel"].contains(scheme) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }

        // تنزيل ملفات .ipa مباشرة عبر Safari/النظام أو download delegate
        if pathLower.hasSuffix(".ipa") {
            if #available(iOS 14.5, *) {
                decisionHandler(.download)
            } else {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
            }
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dest = docs.appendingPathComponent(suggestedFilename)
        try? FileManager.default.removeItem(at: dest)
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "اكتمل التنزيل",
                message: "تم حفظ الملف داخل مجلد Reaxi Store في تطبيق الملفات.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "حسناً", style: .default))
            self.present(alert, animated: true)
        }
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }
}
