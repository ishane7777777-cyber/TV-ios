import SwiftUI
import WebKit

struct WebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WebViewContainer {
        WebViewContainer(url: url)
    }

    func updateUIView(_ uiView: WebViewContainer, context: Context) {}
}

/// 承载 WKWebView 的容器：自带加载中 / 加载失败 / 重试 三种状态，
/// 避免出现「纯黑屏无法判断是加载慢还是出错」的情况。
final class WebViewContainer: UIView {
    private let url: URL
    private var webView: WKWebView!
    private var navDelegate: NavigationDelegate?

    private let overlay = UIView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private var watchdog: Timer?

    init(url: URL) {
        self.url = url
        super.init(frame: .zero)
        backgroundColor = .black
        buildWebView()
        buildOverlay()
        startLoad()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - 构建

    private func buildWebView() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.allowsBackForwardNavigationGestures = true
        wv.scrollView.minimumZoomScale = 1
        wv.scrollView.maximumZoomScale = 1
        wv.scrollView.bounces = false
        wv.isOpaque = true
        wv.backgroundColor = .black
        wv.scrollView.backgroundColor = .black
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1 LibreTViOS"

        let delegate = NavigationDelegate(owner: self)
        wv.navigationDelegate = delegate
        wv.uiDelegate = delegate
        navDelegate = delegate

        addSubview(wv)
        NSLayoutConstraint.activate([
            wv.topAnchor.constraint(equalTo: topAnchor),
            wv.leadingAnchor.constraint(equalTo: leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: trailingAnchor),
            wv.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        webView = wv
    }

    private func buildOverlay() {
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.backgroundColor = UIColor(red: 0.043, green: 0.063, blue: 0.102, alpha: 1)
        addSubview(overlay)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .white
        spinner.hidesWhenStopped = true

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.textColor = UIColor(white: 0.75, alpha: 1)
        messageLabel.font = .systemFont(ofSize: 14)
        messageLabel.numberOfLines = 0
        messageLabel.textAlignment = .center
        messageLabel.text = "正在加载…"

        retryButton.translatesAutoresizingMaskIntoConstraints = false
        retryButton.setTitle("重试", for: .normal)
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        retryButton.backgroundColor = UIColor(red: 0.95, green: 0.65, blue: 0.20, alpha: 1)
        retryButton.layer.cornerRadius = 18
        retryButton.contentEdgeInsets = UIEdgeInsets(top: 8, left: 28, bottom: 8, right: 28)
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [spinner, messageLabel, retryButton])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        overlay.addSubview(stack)

        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: topAnchor),
            overlay.leadingAnchor.constraint(equalTo: leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: overlay.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: overlay.trailingAnchor, constant: -32)
        ])
    }

    // MARK: - 加载状态

    private func startLoad() {
        overlay.isHidden = false
        retryButton.isHidden = true
        messageLabel.text = "正在加载…"
        messageLabel.textColor = UIColor(white: 0.75, alpha: 1)
        spinner.startAnimating()

        webView.load(URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 30))

        // 30 秒仍未完成，给出可操作的提示（不中断加载，页面若后续加载成功仍会正常显示）
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
            guard let self = self, !self.overlay.isHidden, self.webView.isLoading else { return }
            self.showError("加载超时\n请检查手机网络后点重试")
        }
    }

    fileprivate func showLoading() {
        overlay.isHidden = false
        retryButton.isHidden = true
        spinner.startAnimating()
        messageLabel.text = "正在加载…"
        messageLabel.textColor = UIColor(white: 0.75, alpha: 1)
    }

    fileprivate func showError(_ text: String) {
        watchdog?.invalidate()
        overlay.isHidden = false
        spinner.stopAnimating()
        retryButton.isHidden = false
        messageLabel.text = text
        messageLabel.textColor = .white
    }

    fileprivate func showContent() {
        watchdog?.invalidate()
        overlay.isHidden = true
        spinner.stopAnimating()
    }

    @objc private func retryTapped() {
        startLoad()
    }

    // MARK: - 导航代理

    fileprivate final class NavigationDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
        private weak var owner: WebViewContainer?

        init(owner: WebViewContainer) {
            self.owner = owner
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            owner?.showLoading()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            owner?.showContent()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            handle(error)
        }

        private func handle(_ error: Error) {
            let ns = error as NSError
            // 用户主动取消 / 被新请求打断，不提示
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
            // 页面内某个子资源失败通常不影响主页面，等 didFinish 收尾
            if ns.code == NSURLErrorCancelled { return }
            owner?.showError("加载失败（\(ns.code)）\n\(ns.localizedDescription)\n请检查网络后点重试")
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow); return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if ["tel", "telprompt", "mailto", "sms", "itms-apps", "itms-appss", "itms"].contains(scheme) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }

    deinit {
        watchdog?.invalidate()
    }
}
