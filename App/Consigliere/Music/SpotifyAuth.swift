import AppKit
import CryptoKit
import Foundation
import Network

/// Logs in to Adi's own Spotify account, once, so Consigliere can read his playlists, recently played and
/// liked songs, and tell Spotify what to play.
///
/// Why: until 6 December 2026 Consigliere used a "client credentials" key, which logs in as an anonymous app.
/// It can search Spotify but can see nothing of his: no playlists, no history. The iPod needs exactly those.
///
/// How it works, in plain words (Spotify calls it "authorization code with PKCE"):
///   1. Consigliere opens Spotify's own login page in the browser, asking for the permissions listed in `scopes`.
///   2. He says yes. Spotify sends the browser back to http://127.0.0.1:8973/callback, an address that only
///      exists on this Mac: for those few seconds Consigliere listens there (`Callback` below) and catches it.
///   3. Consigliere trades the one-time code for two keys: a short-lived "access token" (an hour) for each
///      request, and a long-lived "refresh token" that gets a new access token without logging in again.
///      The refresh token lives in the Keychain, never in a file or a log.
/// No password ever passes through Consigliere, and no client secret is needed for this kind of login.
///
/// The one setup step: in developer.spotify.com → his app → Settings → Redirect URIs, add the address above.
@MainActor
final class SpotifyAuth {
    static let shared = SpotifyAuth()

    static let redirectURI = "http://127.0.0.1:8973/callback"
    /// Posted when someone asks to log in before the Client ID is set: the Brain opens Settings → Music,
    /// where the Connect Spotify card walks them through it.
    static let openSetup = Notification.Name("consigliere.spotify.openSetup")
    static let port: UInt16 = 8973
    static let refreshAccount = "spotify-refresh-token"
    static let scopes = [
        "user-read-private", "user-read-recently-played", "user-top-read", "user-follow-read",
        "playlist-read-private", "playlist-read-collaborative", "user-library-read", "user-library-modify",
        "user-read-playback-state", "user-modify-playback-state", "user-read-currently-playing"
    ]

    private var accessToken: String?
    private var expiresAt = Date.distantPast
    private var callback: Callback?
    private var refreshing: Task<String?, Never>?

    var clientID: String { AskClient.Keychain.read(account: MusicPlayer.clientIDAccount) ?? "" }
    /// Read from the Keychain once and then remembered: the player asks on every redraw, and a Keychain read
    /// each time was slow (and, from a differently signed test build, froze waiting for a password).
    private var knownLoggedIn: Bool?
    var isLoggedIn: Bool {
        if let known = knownLoggedIn { return known }
        let value = !(AskClient.Keychain.read(account: SpotifyAuth.refreshAccount) ?? "").isEmpty
        knownLoggedIn = value
        return value
    }

    // MARK: Logging in

    /// Opens Spotify's login page and waits for the answer. `done` gets nil on success, or a sentence to show.
    func logIn(done: @escaping (String?) -> Void) {
        let id = clientID
        guard !id.isEmpty else {
            done("Paste the Spotify Client ID in Settings first.")
            return
        }
        let verifier = SpotifyAuth.randomString(64)
        let state = SpotifyAuth.randomString(16)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL

        callback?.stop()
        let listener = Callback(port: SpotifyAuth.port) { [weak self] code, returnedState, error in
            Task { @MainActor in
                guard let self = self else { return }
                self.callback = nil
                if let error = error { done(error); return }
                guard returnedState == state, let code = code else { done("Spotify's answer did not match. Try again."); return }
                done(await self.exchange(code: code, verifier: verifier, clientID: id))
            }
        }
        guard listener.start() else {
            done("Port 8973 is busy, so Spotify cannot answer. Quit whatever uses it and try again.")
            return
        }
        callback = listener

        var parts = URLComponents(string: "https://accounts.spotify.com/authorize")!
        parts.queryItems = [
            URLQueryItem(name: "client_id", value: id),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: SpotifyAuth.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: SpotifyAuth.scopes.joined(separator: " "))
        ]
        if let url = parts.url { NSWorkspace.shared.open(url) }
    }

    func logOut() {
        AskClient.Keychain.write("", account: SpotifyAuth.refreshAccount)
        knownLoggedIn = false
        accessToken = nil
        expiresAt = .distantPast
    }

    // MARK: Tokens

    /// A valid access token, refreshed when it is about to run out. Nil when not logged in or Spotify refuses.
    func token() async -> String? {
        if let token = accessToken, Date() < expiresAt.addingTimeInterval(-60) { return token }
        if let running = refreshing { return await running.value }
        let task = Task<String?, Never> { await self.refresh() }
        refreshing = task
        let result = await task.value
        refreshing = nil
        return result
    }

    /// The token is wrong (Spotify said 401): forget it so the next `token()` fetches a fresh one.
    func invalidate() {
        accessToken = nil
        expiresAt = .distantPast
    }

    private func refresh() async -> String? {
        guard let refresh = AskClient.Keychain.read(account: SpotifyAuth.refreshAccount), !refresh.isEmpty else { return nil }
        let answer = await post(["grant_type": "refresh_token", "refresh_token": refresh, "client_id": clientID])
        guard case .success(let tokens) = answer else { return nil }
        store(tokens)
        return tokens.access_token
    }

    private func exchange(code: String, verifier: String, clientID: String) async -> String? {
        let answer = await post(["grant_type": "authorization_code", "code": code, "redirect_uri": SpotifyAuth.redirectURI,
                                 "client_id": clientID, "code_verifier": verifier])
        switch answer {
        case .success(let tokens):
            store(tokens)
            return nil
        case .failure(let message):
            return message
        }
    }

    private func store(_ tokens: Tokens) {
        accessToken = tokens.access_token
        expiresAt = Date().addingTimeInterval(TimeInterval(tokens.expires_in ?? 3600))
        // Spotify sometimes hands out a new refresh token; the old one then stops working.
        if let refresh = tokens.refresh_token, !refresh.isEmpty {
            AskClient.Keychain.write(refresh, account: SpotifyAuth.refreshAccount)
            knownLoggedIn = true
        }
    }

    private struct Tokens: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int?
    }

    private enum Answer { case success(Tokens), failure(String) }

    private func post(_ form: [String: String]) async -> Answer {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.map { "\($0.key)=\(SpotifyAuth.formEncode($0.value))" }.joined(separator: "&").utf8)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                let body = String(decoding: data.prefix(300), as: UTF8.self)
                NSLog("Consigliere: Spotify login said \(status): \(body)")
                if body.contains("redirect_uri") { return .failure("Add \(SpotifyAuth.redirectURI) to the app's Redirect URIs on developer.spotify.com.") }
                return .failure("Spotify said no (\(status)). Try logging in again.")
            }
            return .success(try JSONDecoder().decode(Tokens.self, from: data))
        } catch {
            return .failure("Could not reach Spotify. Check the internet.")
        }
    }

    // MARK: Small helpers

    private static func randomString(_ length: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in letters[Int(generator.next() % UInt64(letters.count))] })
    }

    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

private extension Data {
    /// Base64 with the URL-safe alphabet and no padding, as PKCE wants.
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// The tiny web server that catches Spotify's answer at http://127.0.0.1:8973/callback, then stops.
/// It only listens on this Mac's own address (127.0.0.1), so nothing outside can reach it, and gives up after
/// three minutes if the login is never finished.
private final class Callback: @unchecked Sendable {
    private let port: UInt16
    private let finish: (String?, String?, String?) -> Void
    private var listener: NWListener?
    private var finished = false
    private let queue = DispatchQueue(label: "consigliere.spotify-login")

    init(port: UInt16, finish: @escaping (_ code: String?, _ state: String?, _ error: String?) -> Void) {
        self.port = port
        self.finish = finish
    }

    func start() -> Bool {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else { return false }
        listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
        listener.start(queue: queue)
        self.listener = listener
        queue.asyncAfter(deadline: .now() + 180) { [weak self] in self?.complete(nil, nil, "The Spotify login timed out. Try again.") }
        return true
    }

    func stop() {
        queue.async { self.finished = true; self.listener?.cancel(); self.listener = nil }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self = self else { return }
            let request = String(decoding: data ?? Data(), as: UTF8.self)
            // The first line is "GET /callback?code=…&state=… HTTP/1.1".
            let target = request.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            let items = URLComponents(string: "http://127.0.0.1" + target)?.queryItems ?? []
            let value = { (name: String) in items.first { $0.name == name }?.value }
            guard target.hasPrefix("/callback") else {
                connection.send(content: Callback.page(status: "404 Not Found", text: "Nothing here."), completion: .contentProcessed { _ in connection.cancel() })
                return
            }
            let error = value("error")
            let text = error == nil ? "Consigliere is connected to Spotify. You can close this tab." : "Spotify was not connected (\(error!)). You can close this tab."
            connection.send(content: Callback.page(status: "200 OK", text: text), completion: .contentProcessed { _ in connection.cancel() })
            self.complete(value("code"), value("state"), error.map { _ in "Spotify was not connected." })
        }
    }

    private func complete(_ code: String?, _ state: String?, _ error: String?) {
        guard !finished else { return }
        finished = true
        listener?.cancel()
        listener = nil
        finish(code, state, error)
    }

    private static func page(status: String, text: String) -> Data {
        let html = "<!doctype html><meta charset=utf-8><title>Consigliere</title><body style=\"font:18px -apple-system;background:#111;color:#eee;display:grid;place-items:center;height:90vh\"><p>\(text)</p>"
        return Data("HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)".utf8)
    }
}
