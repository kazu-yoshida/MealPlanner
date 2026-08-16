import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    var webView: WKWebView!

    override func loadView() {
        let config = WKWebViewConfiguration()

        // localStorage を有効化
        config.preferences.javaScriptEnabled = true
        config.websiteDataStore = WKWebsiteDataStore.default()

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // バンドル内の index.html を読み込む
        // Note: PBXFileSystemSynchronizedRootGroup はビルド時に "Web/" フォルダの
        // 階層を保持せず、index.html をバンドル直下にコピーするため、
        // "Web" サブディレクトリ指定では見つからない。まずサブディレクトリなしで探し、
        // 念のためサブディレクトリありでもフォールバック検索する。
        if let url = Bundle.main.url(forResource: "index", withExtension: "html")
            ?? Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            print("[MealPlanner] index.html not found in app bundle")
            loadMissingResourceError()
        }
    }

    private func loadMissingResourceError() {
        let html = """
        <html><body style="font-family: -apple-system; padding: 24px; color: #c0392b;">
        <h2>読み込みエラー</h2>
        <p>index.html がアプリバンドル内に見つかりませんでした。</p>
        </body></html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    // 外部リンク（楽天レシピ・Googleカレンダー）はSafariで開く
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url,
           navigationAction.navigationType == .linkActivated,
           !url.isFileURL {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // ナビゲーション失敗をXcodeコンソールに出力（デバッグ用）
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("[MealPlanner] webView didFail: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("[MealPlanner] webView didFailProvisionalNavigation: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        print("[MealPlanner] webView didFinish loading")
    }
}
