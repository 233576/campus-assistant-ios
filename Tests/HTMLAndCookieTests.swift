import XCTest
@testable import CampusAssistant

final class HTMLInputParserTests: XCTestCase {
    private func input(_ id: String, in inputs: [HTMLInput]) -> HTMLInput? {
        inputs.first { $0.id == id }
    }

    func testExtractsServerInputsAndIgnoresNonMarkup() {
        let html = #"""
        <!DOCTYPE html>
        <!-- <input id="fake" value="no"> -->
        <!--[if IE]><input id="conditionalFake" value="no"><![endif]-->
        <SCRIPT>const template = '<input id="insideScript" value="no">';</SCRIPT>
        <style>.x::before { content: "<input id='insideStyle'>"; }</style>
        <textarea><input id="insideTextarea" value="no"></textarea>
        <title><input id="insideTitle"></title>
        <div data-x="<input id='insideAttr'>">正文</div>
        <INPUT ID="csrftoken" VALUE="abc&amp;def">
        <input type='hidden' name='mmsfjm' value='0'/>
        <input id="sessionUserKey" value="20240001">
        <input type="text" value="first" VALUE="second" data-x='a"b' disabled>
        <input type="checkbox" name="flag" checked>
        """#
        let inputs = HTMLInputParser.inputs(in: html)
        XCTAssertEqual(inputs.count, 5)
        XCTAssertEqual(input("csrftoken", in: inputs)?.value, "abc&def")
        XCTAssertEqual(input("csrftoken", in: inputs)?.attributes["id"], "csrftoken")

        let mmsfjm = inputs.first { $0.name == "mmsfjm" }
        XCTAssertEqual(mmsfjm?.value, "0")
        XCTAssertEqual(mmsfjm?.attributes["type"], "hidden")
        XCTAssertNil(mmsfjm?.id)

        XCTAssertEqual(input("sessionUserKey", in: inputs)?.value, "20240001")
        XCTAssertNil(input("fake", in: inputs))
        XCTAssertNil(input("conditionalFake", in: inputs))
        XCTAssertNil(input("insideScript", in: inputs))
        XCTAssertNil(input("insideStyle", in: inputs))
        XCTAssertNil(input("insideTextarea", in: inputs))
        XCTAssertNil(input("insideTitle", in: inputs))
        XCTAssertNil(input("insideAttr", in: inputs))

        let text = inputs[3]
        XCTAssertEqual(text.value, "first")
        XCTAssertEqual(text.attributes["data-x"], "a\"b")
        XCTAssertEqual(text.attributes["disabled"], "")
        XCTAssertEqual(inputs[4].value, "")
        XCTAssertEqual(inputs[4].attributes["checked"], "")
    }

    func testUnquotedAndBooleanAttributes() {
        let html = "<input name=mmsfjm type=hidden value=0><input name=empty value=><input name=bare disabled>"
        let inputs = HTMLInputParser.inputs(in: html)
        XCTAssertEqual(inputs.count, 3)
        XCTAssertEqual(inputs[0].name, "mmsfjm")
        XCTAssertEqual(inputs[0].attributes["type"], "hidden")
        XCTAssertEqual(inputs[0].value, "0")
        XCTAssertEqual(inputs[1].value, "")
        XCTAssertEqual(inputs[2].value, "")
        XCTAssertEqual(inputs[2].attributes["disabled"], "")
        XCTAssertNil(inputs[2].attributes["bare"])
    }

    func testLeadingWhitespaceAndAttributesWithoutValue() {
        let html = """
        <input   id = "csrftoken"   value = "token-123" >
        <input name="empty" readonly data-empty=''>
        <input name="no-value" >
        """
        let inputs = HTMLInputParser.inputs(in: html)
        XCTAssertEqual(inputs.count, 3)
        XCTAssertEqual(input("csrftoken", in: inputs)?.value, "token-123")
        XCTAssertEqual(inputs[1].attributes["readonly"], "")
        XCTAssertEqual(inputs[1].value, "")
        XCTAssertEqual(inputs[2].value, "")
    }

    func testMalformedAndTruncatedMarkupDoesNotCrash() {
        XCTAssertTrue(HTMLInputParser.inputs(in: "").isEmpty)
        XCTAssertTrue(HTMLInputParser.inputs(in: "<div class='never-closed").isEmpty)
        XCTAssertTrue(HTMLInputParser.inputs(in: "<!-- never closed <input id='x' value='1'>").isEmpty)
        XCTAssertTrue(HTMLInputParser.inputs(in: "<script>never closed").isEmpty)
        XCTAssertTrue(HTMLInputParser.inputs(in: "a < b && c > d").isEmpty)

        let truncated = HTMLInputParser.inputs(in: "<input name=\"x\" value=\"abc")
        XCTAssertEqual(truncated.count, 1)
        XCTAssertEqual(truncated.first?.name, "x")
        XCTAssertEqual(truncated.first?.value, "abc")

        let duplicate = HTMLInputParser.inputs(in: "<input name='x' value='one' value='two'>")
        XCTAssertEqual(duplicate.first?.value, "one")
    }

    func testClosingRawTextTagsAreCaseInsensitiveAndNeedADelimiter() {
        let html = """
        <script>var x = '<script>' + '<input id="first">';</script data-ignore><input id="real">
        <script>var y = "</scripture><input id='fake'>";</script><input id="alsoReal">
        """
        let inputs = HTMLInputParser.inputs(in: html)
        XCTAssertEqual(inputs.map { $0.id }, ["real", "alsoReal"])
    }

    func testDecodesNamedNumericAndHexCharacterReferences() {
        let input = "a &amp; b &lt; c &gt; d &quot;q&quot; &apos;s&apos; &#x4E2D;&#25968;&#x1F680; &nbsp;"
        XCTAssertEqual(
            HTMLInputParser.decodeEntityReferences(input),
            "a & b < c > d \"q\" 's' 中数🚀 \u{00A0}"
        )
        XCTAssertEqual(HTMLInputParser.decodeEntityReferences("plain text"), "plain text")
        XCTAssertEqual(HTMLInputParser.decodeEntityReferences("&unknown; &amp"), "&unknown; &amp")
        XCTAssertEqual(HTMLInputParser.decodeEntityReferences("&#0;"), "\u{0000}")
        XCTAssertEqual(HTMLInputParser.decodeEntityReferences("&#xZZ;"), "&#xZZ;")
        // References longer than the small parser's bound are left untouched.
        XCTAssertEqual(HTMLInputParser.decodeEntityReferences("&unknownlongname;"), "&unknownlongname;")
        XCTAssertEqual(
            HTMLInputParser.decodeEntityReferences("&amp; &unknownlongname; &lt;"),
            "& &unknownlongname; <"
        )
    }

    func testDecodedEntitiesAreUsedInInputValues() {
        let html = "<input id=x value='&#x4E2D;&#25968;&amp;&quot;&#39;'>"
        XCTAssertEqual(HTMLInputParser.inputs(in: html).first?.value, "中数&\"'")
        let data = Data(html.utf8)
        XCTAssertEqual(HTMLInputParser.inputs(in: data).first?.value, "中数&\"'")
    }
}

final class CookieAndEncodingTests: XCTestCase {
    func testCookiePairsSplitOnFirstEqualsAndTrimWhitespace() throws {
        let pairs = try CookieParser.pairs(from: " JSESSIONID = abc123 ; route = node=2 ; ; token= ; empty=")
        XCTAssertEqual(pairs.count, 4)
        XCTAssertEqual(pairs[0].name, "JSESSIONID")
        XCTAssertEqual(pairs[0].value, "abc123")
        XCTAssertEqual(pairs[1].name, "route")
        XCTAssertEqual(pairs[1].value, "node=2")
        XCTAssertEqual(pairs[2].name, "token")
        XCTAssertEqual(pairs[2].value, "")
        XCTAssertEqual(pairs[3].name, "empty")
        XCTAssertEqual(pairs[3].value, "")
    }

    func testCookiePairsRejectMissingNamesOrEquals() {
        makeTestCookieError { _ = try CookieParser.pairs(from: "") }
        makeTestCookieError { _ = try CookieParser.pairs(from: " ; ; ") }
        makeTestCookieError { _ = try CookieParser.pairs(from: "no-equals-sign") }
        makeTestCookieError { _ = try CookieParser.pairs(from: "good=1; broken") }
        makeTestCookieError { _ = try CookieParser.pairs(from: "=value") }
        makeTestCookieError { _ = try CookieParser.pairs(from: "good=1; =value") }
    }

    func testCookiesAreScopedToServerAndSecureOnlyForHTTPS() throws {
        let https = URL(string: "https://jw.example.edu.cn/")!
        let secureCookies = try CookieParser.cookies(from: "JSESSIONID=abc123; route=b2", for: https)
        XCTAssertEqual(secureCookies.count, 2)
        XCTAssertEqual(secureCookies[0].name, "JSESSIONID")
        XCTAssertEqual(secureCookies[0].value, "abc123")
        XCTAssertEqual(secureCookies[0].domain, "jw.example.edu.cn")
        XCTAssertEqual(secureCookies[0].path, "/")
        XCTAssertTrue(secureCookies[0].isSecure)
        XCTAssertEqual(secureCookies[1].name, "route")
        XCTAssertEqual(secureCookies[1].value, "b2")

        let http = URL(string: "http://10.10.10.19/")!
        let plainCookies = try CookieParser.cookies(from: "JSESSIONID=plain", for: http)
        XCTAssertEqual(plainCookies.count, 1)
        XCTAssertEqual(plainCookies[0].domain, "10.10.10.19")
        XCTAssertFalse(plainCookies[0].isSecure)
        XCTAssertEqual(plainCookies[0].value, "plain")
    }

    func testCookieInsertionRejectsMissingHostAndMalformedPairs() {
        makeTestCookieError {
            _ = try CookieParser.cookies(from: "a=1", for: URL(string: "file:///tmp/cookies")!)
        }
        makeTestCookieError {
            _ = try CookieParser.cookies(from: "malformed", for: URL(string: "https://jw.example.edu.cn/")!)
        }
    }

    func testFormEncodingUsesUTF8PercentEncodingAndApplicationRules() {
        let encoded = ElytraClient.formEncoded([
            ("filter_list[0]", "高等 数学&"),
            ("x", "a+b"),
            ("empty", ""),
            ("safe", "AZaz09-._*"),
            ("中文键", "值/=" )
        ])
        XCTAssertEqual(
            encoded,
            "filter_list%5B0%5D=%E9%AB%98%E7%AD%89%20%E6%95%B0%E5%AD%A6%26&x=a%2Bb&empty=&safe=AZaz09-._*&%E4%B8%AD%E6%96%87%E9%94%AE=%E5%80%BC%2F%3D"
        )
        XCTAssertEqual(ElytraClient.formEncoded([]), "")
    }
}

final class RSAKeyTests: XCTestCase {
    func testPKCS1DERWrapsPositiveIntegers() {
        let der = RSAKey.externalRepresentation(
            modulus: Data([0x80]),
            exponent: Data([0x01, 0x00, 0x01])
        )
        XCTAssertEqual(
            der.map { Array($0) },
            [0x30, 0x09, 0x02, 0x02, 0x00, 0x80, 0x02, 0x03, 0x01, 0x00, 0x01]
        )
    }

    func testDERStripsLeadingZerosAndSupportsLongLengths() {
        let small = RSAKey.externalRepresentation(
            modulus: Data([0x00, 0x00, 0x01, 0x00]),
            exponent: Data([0x00, 0x00, 0x03])
        )
        XCTAssertEqual(
            small.map { Array($0) },
            [0x30, 0x07, 0x02, 0x02, 0x01, 0x00, 0x02, 0x01, 0x03]
        )

        let modulus = Data([0x80] + [UInt8](repeating: 0x11, count: 255))
        let large = RSAKey.externalRepresentation(modulus: modulus, exponent: Data([0x01, 0x00, 0x01]))
        XCTAssertEqual(large?.count, 270)
        XCTAssertEqual(
            large.map { Array($0.prefix(10)) },
            [0x30, 0x82, 0x01, 0x0A, 0x02, 0x82, 0x01, 0x01, 0x00, 0x80]
        )
    }

    func testDERRejectsEmptyOrZeroParameters() {
        XCTAssertNil(RSAKey.externalRepresentation(modulus: Data(), exponent: Data([0x03])))
        XCTAssertNil(RSAKey.externalRepresentation(modulus: Data([0x03]), exponent: Data()))
        XCTAssertNil(RSAKey.externalRepresentation(modulus: Data([0, 0, 0]), exponent: Data([0x03])))
        XCTAssertNil(RSAKey.externalRepresentation(modulus: Data([0x03]), exponent: Data([0, 0])))
    }

    func testEncryptProducesBase64PKCS1BlockWithGeneratedTestKey() throws {
        // Public test-only modulus (the corresponding private key was discarded).
        let modulus = "79krg7lNzLjkc/cDKiB9EjmsvFjKFVKoPWPXjhgjLkrmJR7MbAa/hY0EiqkiQiq9UXA+sYDYb+TVpuRY2Kq23fjs/G9oODaEa/Q0IMCYIx7G02WrXHEtnNKBwoLwDYPXEKf4OyG2l0qhzGXn2jTRb1VU939Lfpe00nraMT7glC0="
        let encrypted = try RSAKey.encrypt(password: "lnu-elytra-test", modulusBase64: modulus, exponentBase64: "AQAB")
        let decoded = try XCTUnwrap(Data(base64Encoded: encrypted))
        XCTAssertEqual(decoded.count, 128)
        XCTAssertNotEqual(decoded, Data("lnu-elytra-test".utf8))
        // Randomized PKCS#1 v1.5: encrypting twice should not repeat the ciphertext.
        let again = try RSAKey.encrypt(password: "lnu-elytra-test", modulusBase64: modulus, exponentBase64: "AQAB")
        XCTAssertNotEqual(encrypted, again)
    }

    func testEncryptRejectsInvalidPublicKeyParameters() {
        XCTAssertThrowsError(try RSAKey.encrypt(password: "x", modulusBase64: "AAAA", exponentBase64: "AQAB")) { error in
            XCTAssertEqual((error as? ElytraError)?.kind, .rsa)
        }
        XCTAssertThrowsError(try RSAKey.encrypt(password: "x", modulusBase64: "%%%", exponentBase64: "AQAB")) { error in
            // 非法 Base64 字符应在解码阶段失败，而不是被误判成结构无效的 RSA 公钥。
            XCTAssertEqual((error as? ElytraError)?.kind, .base64Decode)
        }
    }
}
