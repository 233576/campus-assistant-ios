import Foundation

/// The course-selection operations used by the UI. `ElytraClient` is the real
/// implementation; tests substitute an actor with scripted results.
protocol CourseService: AnyObject, Sendable {
    func login(username: String, password: String) async throws -> String
    func insertCookies(_ raw: String) async throws
    func clearSession() async
    func checkLogin() async throws -> String
    func initialize() async throws
    func fetchCourses(query: String) async throws -> Course
    func selectCourse(courseId: String, courseDoId: String) async throws -> SelectCourseResponse
}

/// Native port of `lnu-elytra` 0.0.11's `Client`.
///
/// The actor preserves the upstream request sequence:
/// - login: GET login page → csrftoken → (optional public key) → POST form
/// - init: GET selection index → cache hidden inputs → POST display form → cache
/// - search: POST part display → first `kch_id` → POST section query
/// - select: POST selection form
///
/// All cookies live only in this client's private ephemeral URLSession.
actor ElytraClient: CourseService {
    static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Safari/537.36 Edg/149.0.0.0"

    private static let loginPath = "xtgl/login_slogin.html"
    private static let loginMarker = "xtgl/login_slogin.html"
    private static let publicKeyPath = "xtgl/login_getPublicKey.html"
    private static let selectPath = "xsxk/zzxkyzb_xkBcZyZzxkYzb.html?gnmkdm=N253512"
    private static let selectIndexPath = "xsxk/zzxkyzb_cxZzxkYzbIndex.html?gnmkdm=N253512"
    private static let displayPath = "xsxk/zzxkyzb_cxZzxkYzbDisplay.html?gnmkdm=N253512"
    private static let partDisplayPath = "xsxk/zzxkyzb_cxZzxkYzbPartDisplay.html?gnmkdm=N253512"
    private static let querySectionsPath = "xsxk/zzxkyzbjk_cxJxbWithKchZzxkYzb.html?gnmkdm=N253512"

    private let baseURL: URL
    private let session: URLSession
    private let cookieStorage: HTTPCookieStorage?
    private var stores: [String: String] = [:]

    init(baseURLString: String = Endpoint.primary.url) throws {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else {
            throw ElytraError(.urlParseError, "服务地址无效")
        }

        // A user may paste the full login URL. Like the Rust constructor, strip
        // the login suffix and keep the directory prefix as the base.
        var base = components
        var path = base.path
        let suffix = "/" + Self.loginPath
        if path == Self.loginPath {
            path = "/"
        } else if path.hasSuffix(suffix) {
            path = String(path.dropLast(Self.loginPath.count))
        }
        base.query = nil
        base.fragment = nil
        if !path.hasSuffix("/") { path += "/" }
        base.path = path
        guard let normalized = base.url else {
            throw ElytraError(.urlParseError, "服务地址无效")
        }
        self.baseURL = normalized

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        // An ephemeral configuration owns a private in-memory cookie store.
        // It never touches the app-wide shared HTTPCookieStorage, so credentials
        // and server session cookies do not leak between accounts or to disk.
        self.cookieStorage = configuration.httpCookieStorage
        self.session = URLSession(configuration: configuration)
    }

    // MARK: - Authentication

    func login(username: String, password: String) async throws -> String {
        clearCookies()
        do {
            var request = try makeRequest(path: Self.loginPath)
            request.httpMethod = "GET"
            let (loginPage, _) = try await send(request)
            let inputs = HTMLInputParser.inputs(in: loginPage)
            guard let csrf = Self.value(in: inputs, id: "csrftoken") else {
                throw ElytraError(.missing, "Missing field: #csrftoken")
            }

            let plainPassword = inputs.first {
                $0.name == "mmsfjm" && $0.attributes["type"]?.lowercased() == "hidden"
            }?.value == "0"

            let encodedPassword: String
            if plainPassword {
                encodedPassword = password
            } else {
                let publicKeyRequest = try makeRequest(path: Self.publicKeyPath)
                let (keyData, _) = try await send(publicKeyRequest)
                guard let publicKey = try? JSONDecoder().decode(PublicKeyPayload.self, from: keyData) else {
                    throw ElytraError(.network, "无法解析 RSA 公钥响应")
                }
                encodedPassword = try RSAKey.encrypt(
                    password: password,
                    modulusBase64: publicKey.modulus,
                    exponentBase64: publicKey.exponent
                )
            }

            let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
            var loginRequest = try makeRequest(path: "\(Self.loginPath)?time=\(timestamp)")
            loginRequest.httpMethod = "POST"
            loginRequest.setFormBody([
                ("csrftoken", csrf),
                ("yhm", username),
                ("mm", encodedPassword),
                ("language", "zh_CN")
            ])
            let (responsePage, _) = try await send(loginRequest)
            let responseInputs = HTMLInputParser.inputs(in: responsePage)
            guard let account = Self.value(in: responseInputs, id: "sessionUserKey"), account == username else {
                throw ElytraError(.loginFailed, "Login failed")
            }
            return account
        } catch {
            clearCookies()
            throw error
        }
    }

    func insertCookies(_ raw: String) async throws {
        let cookies = try CookieParser.cookies(from: raw, for: baseURL)
        for cookie in cookies {
            cookieStorage?.setCookie(cookie)
        }
    }

    func clearSession() async {
        clearCookies()
        stores.removeAll()
    }

    func checkLogin() async throws -> String {
        let request = try makeRequest(path: Self.loginPath)
        let (data, _) = try await send(request)
        // A valid SSO session can still serve this page at the login URL and
        // embed `#sessionUserKey`. Like the Rust client's `check_login`, decide
        // by the hidden account field, not by the final URL.
        let inputs = HTMLInputParser.inputs(in: data)
        guard let account = Self.value(in: inputs, id: "sessionUserKey") else {
            throw ElytraError(.loginFailed, "Login failed")
        }
        return account
    }

    // MARK: - Course selection

    func initialize() async throws {
        let (indexPage, indexResponse) = try await send(makeRequest(path: Self.selectIndexPath))
        try ensureNotLoginRedirect(indexResponse)
        storeHiddenInputs(from: indexPage)

        guard let xkkzId = stores["firstXkkzId"] else {
            throw ElytraError(.notyetStarted, "[init_firstXkkzId] 不存在，未到选课时间")
        }
        let form: [(String, String)] = [
            ("xkkz_id", xkkzId),
            ("xszxzt", "1"),
            ("kspage", "1")
        ]
        let displayRequest = try makeFormRequest(path: Self.displayPath, form: form)
        let (displayPage, displayResponse) = try await send(displayRequest)
        try ensureNotLoginRedirect(displayResponse)
        storeHiddenInputs(from: displayPage)
    }

    func fetchCourses(query: String) async throws -> Course {
        let partForm: [(String, String)] = [
            ("filter_list[0]", query),
            ("xbm", stores["xbm"] ?? ""),
            ("ccdm", stores["ccdm"] ?? ""),
            ("kklxdm", stores["firstKklxdm"] ?? ""),
            ("xkxnm", stores["xkxnm"] ?? ""),
            ("xkxqm", stores["xkxqm"] ?? ""),
            ("jg_id", stores["jg_id_1"] ?? ""),
            ("xsbj", stores["xsbj"] ?? ""),
            ("mzm", stores["mzm"] ?? ""),
            ("xz", stores["xz"] ?? ""),
            ("bh_id", stores["bh_id"] ?? ""),
            ("xqh_id", stores["xqh_id"] ?? ""),
            ("zyfx_id", stores["zyfx_id"] ?? ""),
            ("xslbdm", stores["xslbdm"] ?? ""),
            ("kspage", "1"),
            ("jspage", "10")
        ]
        let partData = try await postForm(path: Self.partDisplayPath, form: partForm)
        guard let partResponse = try? JSONDecoder().decode(PartDisplayPayload.self, from: partData) else {
            throw ElytraError(.network, "教学班查询响应格式异常")
        }
        guard let first = partResponse.tmpList.first else {
            throw ElytraError(.jxbNotFound, "[~.tmpList.0] 找不到教学班")
        }

        let sectionForm: [(String, String)] = [
            ("filter_list[0]", query),
            ("xkxqm", stores["xkxqm"] ?? ""),
            ("xkxnm", stores["xkxnm"] ?? ""),
            ("xkkz_id", stores["firstXkkzId"] ?? ""),
            ("bklx_id", stores["bklx_id"] ?? ""),
            ("kch_id", first.kchId),
            ("njdm_id", stores["njdm_id"] ?? ""),
            ("xsbj", stores["xsbj"] ?? ""),
            ("xz", stores["xz"] ?? ""),
            ("mzm", stores["mzm"] ?? ""),
            ("kklxdm", stores["firstKklxdm"] ?? ""),
            ("bh_id", stores["bh_id"] ?? ""),
            ("xqh_id", stores["xqh_id"] ?? ""),
            ("xslbdm", stores["xslbdm"] ?? ""),
            ("zyfx_id", stores["zyfx_id"] ?? ""),
            ("jg_id", stores["jg_id_1"] ?? ""),
            ("ccdm", stores["ccdm"] ?? ""),
            ("xbm", stores["xbm"] ?? "")
        ]
        let sectionData = try await postForm(path: Self.querySectionsPath, form: sectionForm)
        guard let sections = try? JSONDecoder().decode([SectionPayload].self, from: sectionData) else {
            throw ElytraError(.network, "教学班列表响应格式异常")
        }
        guard let xkkzId = stores["firstXkkzId"] else {
            throw ElytraError(.missing, "Missing field: [firstXkkzId] when fetch_courses")
        }
        return Course(
            xkkzId: xkkzId,
            kchId: first.kchId,
            jxb: sections.map {
                Jxb(jxbId: $0.jxbId, doId: $0.doJxbId, jsxx: $0.jsxx, sksj: $0.sksj)
            }
        )
    }

    func selectCourse(courseId: String, courseDoId: String) async throws -> SelectCourseResponse {
        let form: [(String, String)] = [
            ("jxb_ids", courseDoId),
            ("kch_id", courseId),
            ("qz", "0"),
            ("njdm_id", stores["njdm_id"] ?? ""),
            ("zyh_id", stores["zyh_id"] ?? "")
        ]
        let data = try await postForm(path: Self.selectPath, form: form)
        guard let decoded = try? JSONDecoder().decode(SelectCourseResponse.self, from: data) else {
            throw ElytraError(.network, "选课响应格式异常")
        }
        return decoded
    }

    // MARK: - HTTP

    private func makeRequest(path: String, method: String = "GET") throws -> URLRequest {
        guard let url = URL(string: path, relativeTo: baseURL)?.absoluteURL,
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https"
        else {
            throw ElytraError(.urlParseError, "无法解析请求地址：\(path)")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        return request
    }

    private func makeFormRequest(path: String, form: [(String, String)]) throws -> URLRequest {
        var request = try makeRequest(path: path, method: "POST")
        request.setFormBody(form)
        return request
    }

    private func postForm(path: String, form: [(String, String)]) async throws -> Data {
        let request = try makeFormRequest(path: path, form: form)
        let (data, response) = try await send(request)
        try ensureNotLoginRedirect(response)
        return data
    }

    /// Sends a request and maps transport failures to `ElytraError.network`.
    /// Cancellation is preserved so structured-concurrency cancellation can
    /// stop an in-flight request promptly.
    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw ElytraError(.network, "网络请求失败：\(error.localizedDescription)")
        } catch {
            throw ElytraError(.network, "网络请求失败：\(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw ElytraError(.network, "无效的服务器响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ElytraError(.network, "HTTP \(http.statusCode)")
        }
        return (data, http)
    }

    private func ensureNotLoginRedirect(_ response: HTTPURLResponse) throws {
        if Self.isLoginRedirect(response) {
            throw ElytraError(.loginFailed, "Login failed")
        }
    }

    static func isLoginRedirect(_ response: HTTPURLResponse) -> Bool {
        response.url?.path.contains(loginMarker) ?? false
    }

    private func storeHiddenInputs(from data: Data) {
        for input in HTMLInputParser.inputs(in: data)
        where input.attributes["type"]?.lowercased() == "hidden" {
            stores[input.name ?? ""] = input.value
        }
    }

    private func clearCookies() {
        if let storage = cookieStorage {
            for cookie in storage.cookies ?? [] {
                storage.deleteCookie(cookie)
            }
        }
    }

    // MARK: - Helpers

    private static func value(in inputs: [HTMLInput], id: String) -> String? {
        inputs.first { $0.id == id }?.value
    }

    static func formEncoded(_ pairs: [(String, String)]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._*")
        return pairs.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return k + "=" + v
        }.joined(separator: "&")
    }

    // MARK: - Wire payloads

    private struct PublicKeyPayload: Decodable {
        let modulus: String
        let exponent: String
    }

    private struct PartDisplayPayload: Decodable {
        let tmpList: [PartDisplayItem]
    }

    private struct PartDisplayItem: Decodable {
        let kchId: String
        enum CodingKeys: String, CodingKey { case kchId = "kch_id" }
    }

    private struct SectionPayload: Decodable {
        let doJxbId: String
        let jsxx: String
        let jxbId: String
        let sksj: String
        enum CodingKeys: String, CodingKey {
            case doJxbId = "do_jxb_id"
            case jsxx
            case jxbId = "jxb_id"
            case sksj
        }
    }
}

private extension URLRequest {
    mutating func setFormBody(_ pairs: [(String, String)]) {
        httpBody = Data(ElytraClient.formEncoded(pairs).utf8)
        setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
    }
}
