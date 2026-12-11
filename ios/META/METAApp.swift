import UIKit
import WebKit
import SafariServices

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = METAViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

final class METAViewController: UIViewController, WKNavigationDelegate, WKUIDelegate,
                                WKScriptMessageHandler, WKDownloadDelegate {
    private let homeURL = URL(string: "https://meta-modular-workspace.onrender.com/")!
    private let allowedHost = "meta-modular-workspace.onrender.com"
    private let maximumExportBytes = 100 * 1024 * 1024
    private var webView: WKWebView!
    private let toolbar = UIToolbar()
    private let progress = UIProgressView(progressViewStyle: .bar)
    private let statusLabel = UILabel()
    private let errorPanel = UIStackView()
    private let errorLabel = UILabel()
    private var progressObservation: NSKeyValueObservation?
    private var backObservation: NSKeyValueObservation?
    private var forwardObservation: NSKeyValueObservation?
    private var downloadURLs: [ObjectIdentifier: URL] = [:]
    private var exportPresented = false
    private var dialogPresented = false

    private lazy var backButton = UIBarButtonItem(image: UIImage(systemName: "chevron.left"),
        style: .plain, target: self, action: #selector(goBack))
    private lazy var forwardButton = UIBarButtonItem(image: UIImage(systemName: "chevron.right"),
        style: .plain, target: self, action: #selector(goForward))
    private lazy var reloadButton = UIBarButtonItem(barButtonSystemItem: .refresh,
        target: self, action: #selector(reloadPage))
    private lazy var browserButton = UIBarButtonItem(image: UIImage(systemName: "safari"),
        style: .plain, target: self, action: #selector(openInBrowser))

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let scripts = configuration.userContentController
        scripts.add(WeakScriptHandler(self), name: "metaExport")
        scripts.addUserScript(WKUserScript(source: Self.exportScript,
            injectionTime: .atDocumentStart, forMainFrameOnly: false))
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground

        toolbar.tintColor = .label
        let title = UILabel()
        title.text = "META"
        title.font = .systemFont(ofSize: 16, weight: .bold)
        title.accessibilityTraits = .header
        backButton.accessibilityLabel = "Back"
        forwardButton.accessibilityLabel = "Forward"
        reloadButton.accessibilityLabel = "Reload META"
        browserButton.accessibilityLabel = "Open page in browser"
        toolbar.items = [backButton, forwardButton, reloadButton,
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(customView: title),
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil), browserButton]

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.text = "Online workspace"
        statusLabel.numberOfLines = 2
        progress.tintColor = .systemGray
        errorPanel.axis = .vertical
        errorPanel.spacing = 18
        errorPanel.alignment = .center
        errorPanel.backgroundColor = .secondarySystemGroupedBackground
        errorPanel.layer.cornerRadius = 16
        errorPanel.isLayoutMarginsRelativeArrangement = true
        errorPanel.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)
        errorLabel.font = .preferredFont(forTextStyle: .body)
        errorLabel.numberOfLines = 0
        errorLabel.textAlignment = .center
        let retry = UIButton(type: .system)
        retry.setTitle("Retry", for: .normal)
        retry.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        retry.addTarget(self, action: #selector(reloadPage), for: .touchUpInside)
        retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        errorPanel.addArrangedSubview(errorLabel)
        errorPanel.addArrangedSubview(retry)
        errorPanel.isHidden = true

        let components: [UIView] = [webView, toolbar, progress, statusLabel, errorPanel]
        for item in components {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: safe.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 44),
            progress.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            progress.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            progress.heightAnchor.constraint(equalToConstant: 2),
            webView.topAnchor.constraint(equalTo: progress.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            statusLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            statusLabel.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            statusLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 24),
            errorPanel.centerXAnchor.constraint(equalTo: webView.centerXAnchor),
            errorPanel.centerYAnchor.constraint(equalTo: webView.centerYAnchor),
            errorPanel.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
            errorPanel.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 24),
            errorPanel.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -24)
        ])
        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            self?.progress.progress = Float(webView.estimatedProgress)
            self?.progress.isHidden = webView.estimatedProgress >= 1
        }
        backObservation = webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] webView, _ in
            self?.backButton.isEnabled = webView.canGoBack
        }
        forwardObservation = webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] webView, _ in
            self?.forwardButton.isEnabled = webView.canGoForward
        }
        webView.load(URLRequest(url: homeURL))
    }

    @objc private func goBack() { if webView.canGoBack { webView.goBack() } }
    @objc private func goForward() { if webView.canGoForward { webView.goForward() } }
    @objc private func reloadPage() {
        errorPanel.isHidden = true
        if webView.url == nil { webView.load(URLRequest(url: homeURL)) }
        else { webView.reload() }
    }
    @objc private func openInBrowser() { showBrowser(webView.url ?? homeURL) }

    private func showBrowser(_ url: URL) {
        guard url.scheme == "https", presentedViewController == nil else { return }
        present(SFSafariViewController(url: url), animated: true)
    }

    private func report(_ message: String) {
        statusLabel.text = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func showLoadError(_ error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        progress.isHidden = true
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorNotConnectedToInternet {
            errorLabel.text = "META needs an internet connection. Connect your iPad, then tap Retry."
        } else {
            errorLabel.text = "META could not load.\n\n" + error.localizedDescription
        }
        errorPanel.isHidden = false
        report("Page could not load")
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorPanel.isHidden = true
        progress.isHidden = false
        report("Loading META…")
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        progress.isHidden = true
        report("Online workspace · Export workspace to keep a file backup")
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        progress.isHidden = true
        errorLabel.text = "The workspace page stopped. Tap Retry to reopen your saved workspace."
        errorPanel.isHidden = false
        report("Reload the workspace to continue")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
        } else if url.scheme == "about" || url.scheme == "blob" || url.scheme == "data" {
            decisionHandler(.allow)
        } else if url.scheme == "https" {
            if url.host == allowedHost || navigationAction.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                showBrowser(url)
            }
        } else {
            decisionHandler(.cancel)
            report("This link cannot open inside META")
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if url.scheme == "https" && url.host == allowedHost {
            webView.load(navigationAction.request)
        } else { showBrowser(url) }
        return nil
    }

    private func presentDialog(_ alert: UIAlertController, cancelled: () -> Void) {
        guard !dialogPresented, presentedViewController == nil else { cancelled(); return }
        dialogPresented = true
        present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: "META", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.dialogPresented = false
            completionHandler()
        })
        presentDialog(alert, cancelled: completionHandler)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "META", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.dialogPresented = false
            completionHandler(false)
        })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.dialogPresented = false
            completionHandler(true)
        })
        presentDialog(alert, cancelled: { completionHandler(false) })
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: "META", message: prompt, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = defaultText
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.isSecureTextEntry = prompt.localizedCaseInsensitiveContains("password")
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.dialogPresented = false
            completionHandler(nil)
        })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self, weak alert] _ in
            self?.dialogPresented = false
            completionHandler(alert?.textFields?.first?.text)
        })
        presentDialog(alert, cancelled: { completionHandler(nil) })
    }

    private func temporaryExportURL(name: String) throws -> URL {
        let forbidden = CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
        var name = name.components(separatedBy: forbidden).joined(separator: "_")
        name = String(name.prefix(160))
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name == "." || name == ".." {
            name = "META-export.json"
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("META-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(name, isDirectory: false)
    }

    private func presentExport(_ url: URL) {
        guard !exportPresented, presentedViewController == nil else {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            report("Finish the current dialog before exporting another file")
            return
        }
        exportPresented = true
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.barButtonItem = browserButton
        sheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
            self?.exportPresented = false
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            if let error = error { self?.report("Export failed: " + error.localizedDescription) }
            else { self?.report(completed ? "Export completed" : "Export cancelled") }
        }
        report("Choose Save to Files or another destination")
        present(sheet, animated: true)
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard message.name == "metaExport", origin.protocol == "https",
              origin.host == allowedHost, origin.port == 0 || origin.port == 443,
              let body = message.body as? [String: Any] else { return }
        if let error = body["error"] as? String {
            report("Export failed: " + String(error.prefix(250)))
            return
        }
        guard let encoded = body["base64"] as? String,
              encoded.utf8.count <= ((maximumExportBytes + 2) / 3) * 4,
              let data = Data(base64Encoded: encoded), data.count <= maximumExportBytes else {
            report("The export could not be read or exceeds 100 MB")
            return
        }
        do {
            let url = try temporaryExportURL(name: body["name"] as? String ?? "META-export.json")
            try data.write(to: url, options: .atomic)
            presentExport(url)
        } catch { report("Export failed: " + error.localizedDescription) }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard response.expectedContentLength <= Int64(maximumExportBytes) else {
            completionHandler(nil)
            report("The download exceeds 100 MB")
            return
        }
        do {
            let url = try temporaryExportURL(name: suggestedFilename)
            downloadURLs[ObjectIdentifier(download)] = url
            completionHandler(url)
        } catch {
            completionHandler(nil)
            report("Download failed: " + error.localizedDescription)
        }
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let url = downloadURLs.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size > maximumExportBytes {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            report("The download exceeds 100 MB")
        } else { presentExport(url) }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let url = downloadURLs.removeValue(forKey: ObjectIdentifier(download)) {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        report("Download failed: " + error.localizedDescription)
    }

    private static let exportScript = #"""
    (() => {
      if (location.protocol !== 'https:' || location.hostname !== 'meta-modular-workspace.onrender.com') return;
      const bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.metaExport;
      if (!bridge) return;
      let reading = false;
      document.addEventListener('click', async event => {
        const anchor = event.target instanceof Element ? event.target.closest('a[download]') : null;
        if (!anchor || !/^(blob:|data:)/i.test(anchor.href)) return;
        event.preventDefault();
        event.stopImmediatePropagation();
        if (reading) return;
        reading = true;
        try {
          const response = await fetch(anchor.href);
          if (!response.ok) throw new Error('Could not read the exported file');
          const blob = await response.blob();
          if (blob.size > 100 * 1024 * 1024) throw new Error('Export exceeds 100 MB');
          const encoded = await new Promise((resolve, reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(String(reader.result));
            reader.onerror = () => reject(new Error('Could not encode the exported file'));
            reader.readAsDataURL(blob);
          });
          bridge.postMessage({name: anchor.download || 'META-export.json', base64: encoded.slice(encoded.indexOf(',') + 1)});
        } catch (error) {
          bridge.postMessage({error: error && error.message ? error.message : String(error)});
        } finally { reading = false; }
      }, true);
    })();
    """#
}
