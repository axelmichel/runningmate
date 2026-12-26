import AuthenticationServices
import Flutter
import UIKit
import WebKit

/// Shows the sign-in page of a provider and hands over the ticket it ends with, for
/// `lib/providers/sign_in_page.dart`: either `ticket`, or the text of the page that says that the
/// login succeeded as `page`. Nothing that is entered is read, and nothing of the page is kept: its
/// cookies are gone when it closes. The script that comes with it only styles the page.
final class SignInPage: UIViewController, WKNavigationDelegate, WKUIDelegate,
  UIAdaptivePresentationControllerDelegate
{
  private let start: URL
  private let returnTo: URL
  private let endsAt: Set<String>
  private let successTitle: String
  private let heading: String
  private let script: String
  private let noteLabel = UILabel()
  private let noteRow = UIStackView()
  private var finish: FlutterResult?
  private var hasShownPage = false
  private var webView: WKWebView!

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "runningmate/sign_in_page", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "browse" {
        return SignInBrowser.show(call.arguments, in: topController()?.view.window, result)
      }
      guard call.method == "show" else { return result(FlutterMethodNotImplemented) }
      guard let arguments = call.arguments as? [String: Any],
        let url = (arguments["url"] as? String).flatMap(URL.init(string:)),
        let returnTo = (arguments["returnTo"] as? String).flatMap(URL.init(string:)),
        let endsAt = arguments["endsAt"] as? [String],
        let successTitle = arguments["successTitle"] as? String,
        let title = arguments["title"] as? String,
        let note = arguments["note"] as? String,
        let script = arguments["script"] as? String
      else {
        return result(FlutterError(code: "unexpected", message: "arguments", details: nil))
      }
      guard let presenter = topController() else {
        return result(FlutterError(code: "unexpected", message: "no window", details: nil))
      }
      let page = SignInPage(
        start: url, returnTo: returnTo, endsAt: Set(endsAt), successTitle: successTitle,
        heading: title, note: note, script: script, finish: result)
      let navigation = UINavigationController(rootViewController: page)
      navigation.presentationController?.delegate = page
      presenter.present(navigation, animated: true)
    }
  }

  private static func topController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  private init(
    start: URL, returnTo: URL, endsAt: Set<String>, successTitle: String,
    heading: String, note: String, script: String, finish: @escaping FlutterResult
  ) {
    self.start = start
    self.returnTo = returnTo
    self.endsAt = endsAt
    self.successTitle = successTitle
    self.heading = heading
    self.script = script
    noteLabel.text = note
    self.finish = finish
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("not used")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.userContentController.addUserScript(
      WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    webView = WKWebView(frame: .zero, configuration: configuration)
    webView.navigationDelegate = self
    webView.uiDelegate = self
    // The background of the app, in light and dark.
    view.backgroundColor = UIColor(named: "LaunchBackground")
    layOut()
    showHeading()
    navigationItem.leftBarButtonItem = UIBarButtonItem(
      barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
    webView.load(URLRequest(url: start))
  }

  /// The note above the page.
  private func layOut() {
    noteLabel.font = .preferredFont(forTextStyle: .footnote)
    noteLabel.adjustsFontForContentSizeCategory = true
    noteLabel.textColor = .secondaryLabel
    noteLabel.textAlignment = .center
    noteLabel.numberOfLines = 0
    noteRow.addArrangedSubview(noteLabel)
    noteRow.isLayoutMarginsRelativeArrangement = true
    noteRow.directionalLayoutMargins = NSDirectionalEdgeInsets(
      top: 4, leading: 16, bottom: 8, trailing: 16)
    let column = UIStackView(arrangedSubviews: [noteRow, webView])
    column.axis = .vertical
    column.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(column)
    NSLayoutConstraint.activate([
      column.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      column.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      column.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      column.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }

  /// Says whose page it is. A long one gets smaller instead of being cut off.
  private func showHeading() {
    title = heading
    let label = UILabel()
    label.text = heading
    label.font = .preferredFont(forTextStyle: .headline)
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.6
    navigationItem.titleView = label
  }

  @objc private func cancel() {
    end(with: nil)
  }

  /// Swiped away.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    end(with: nil)
  }

  /// Answers once; the page can go on loading while it closes.
  private func end(with result: Any?) {
    guard let finish = finish else { return }
    self.finish = nil
    webView.stopLoading()
    if presentingViewController == nil {
      finish(result)
    } else {
      dismiss(animated: true) { finish(result) }
    }
  }

  private func fail(_ code: String, _ message: String) {
    end(with: FlutterError(code: code, message: message, details: nil))
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard navigationAction.targetFrame?.isMainFrame ?? true,
      let url = navigationAction.request.url
    else { return decisionHandler(.allow) }
    let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
    if url.scheme == returnTo.scheme, url.host == returnTo.host, url.path == returnTo.path {
      // Loading it could use up the ticket.
      decisionHandler(.cancel)
      guard let ticket = parts?.queryItems?.first(where: { $0.name == "ticket" })?.value else {
        return fail("unexpected", "signed in without a ticket")
      }
      return end(with: ["ticket": ticket])
    }
    if let host = url.host, endsAt.contains(host) {
      decisionHandler(.cancel)
      return fail("unexpected", "signed in without a ticket")
    }
    decisionHandler(.allow)
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
    decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
  ) {
    // Later pages say themselves what is wrong, such as the password. A check whether a person is
    // there answers with an error, too, and goes on by itself.
    if !hasShownPage, navigationResponse.isForMainFrame,
      let response = navigationResponse.response as? HTTPURLResponse,
      response.statusCode >= 400,
      response.value(forHTTPHeaderField: "cf-mitigated") == nil
    {
      decisionHandler(.cancel)
      let isPassing = response.statusCode == 429 || response.statusCode >= 500
      return fail(isPassing ? "unreachable" : "unexpected", "HTTP \(response.statusCode)")
    }
    decisionHandler(.allow)
  }

  func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    // What the note says is only known of the page that was asked for.
    noteRow.isHidden = webView.url?.host != start.host
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    hasShownPage = true
    guard webView.title == successTitle, webView.url?.scheme == returnTo.scheme,
      webView.url?.host == returnTo.host
    else { return }
    // It need not go on to the address with the ticket by itself. Only this page is read, which has
    // no fields.
    webView.evaluateJavaScript("document.documentElement.outerHTML") { [weak self] page, _ in
      self?.end(with: ["page": page as? String ?? ""])
    }
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    loadingFailed(error)
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    loadingFailed(error)
  }

  private func loadingFailed(_ error: Error) {
    // Others are no trouble with the network: a page that was left before it was loaded.
    let error = error as NSError
    guard error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled else { return }
    fail("unreachable", "error \(error.code)")
  }

  /// A link that asks for a new window opens in this one.
  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    webView.load(navigationAction.request)
    return nil
  }
}

/// Shows the sign-in page of a provider in the browser sheet of iOS and hands over the address it ends
/// with, for `showSignInBrowser` in `lib/providers/sign_in_page.dart`. The app cannot look into it, and
/// nothing of it is kept.
final class SignInBrowser: NSObject, ASWebAuthenticationPresentationContextProviding {
  /// The one that is open; nothing else keeps it.
  private static var current: SignInBrowser?

  private let window: UIWindow
  private var session: ASWebAuthenticationSession?

  private init(in window: UIWindow) {
    self.window = window
  }

  static func show(_ arguments: Any?, in window: UIWindow?, _ result: @escaping FlutterResult) {
    guard let arguments = arguments as? [String: Any],
      let url = (arguments["url"] as? String).flatMap(URL.init(string:)),
      let scheme = arguments["scheme"] as? String
    else {
      return result(FlutterError(code: "unexpected", message: "arguments", details: nil))
    }
    guard let window = window else {
      return result(FlutterError(code: "unexpected", message: "no window", details: nil))
    }
    let browser = SignInBrowser(in: window)
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { end, error in
      DispatchQueue.main.async {
        SignInBrowser.current = nil
        if let end = end { return result(end.absoluteString) }
        if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
          return result(nil)
        }
        let code = (error as NSError?)?.code ?? 0
        result(FlutterError(code: "unexpected", message: "error \(code)", details: nil))
      }
    }
    session.presentationContextProvider = browser
    session.prefersEphemeralWebBrowserSession = true
    browser.session = session
    current = browser
    // Calls back with an error if it cannot start.
    session.start()
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    window
  }
}
