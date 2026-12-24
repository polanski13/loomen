import AppKit
import WebKit

final class Check: NSObject, WKNavigationDelegate {
    let view: WKWebView, script: String
    init(size: CGSize, clock: String, script: String) {
        let setup = WKWebViewConfiguration()
        setup.preferences.inactiveSchedulingPolicy = .none
        view = WKWebView(frame: CGRect(origin: .zero, size: size), configuration: setup)
        self.script = script
        super.init()
        setup.userContentController.addUserScript(WKUserScript(source: clock, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view.navigationDelegate = self
    }
    func webView(_ v: WKWebView, didFail n: WKNavigation!, withError e: Error) { print("VERDICT failed: \(e.localizedDescription)"); exit(1) }
    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { print("VERDICT failed: \(e.localizedDescription)"); exit(1) }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
        v.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
            switch result {
            case let .success(value): print("VERDICT \(value as? String ?? "failed: no answer")")
            case let .failure(error): print("VERDICT failed: \((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)"); exit(1)
            }
            exit(0)
        }
    }
}

let given = CommandLine.arguments, app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let text = given[2...3].map { try! String(contentsOfFile: $0, encoding: .utf8) }
let check = Check(size: CGSize(width: 1360, height: 860), clock: text[0], script: text[1])
check.view.load(URLRequest(url: URL(string: given[1])!))
DispatchQueue.main.asyncAfter(deadline: .now() + 55) { print("VERDICT failed: no result after 55 s"); exit(1) }
app.run()
