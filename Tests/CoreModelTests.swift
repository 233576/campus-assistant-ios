import XCTest
@testable import CampusAssistant

final class GrabPolicyTests: XCTestCase {
    func testFlagOneIsAlwaysSuccess() {
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "1", msg: nil)), .success)
        XCTAssertEqual(
            GrabPolicy.classify(SelectCourseResponse(flag: "1", msg: "超过体育分项，请稍后再试")),
            .success
        )
        XCTAssertFalse(GrabPolicy.isAlreadySelected(SelectCourseResponse(flag: "1", msg: "只能选一个教学班")))
    }

    func testAlreadySelectedRequiresFailureFlagAndDocumentedPhrase() {
        let already = SelectCourseResponse(flag: "0", msg: "一门课程只能选一个教学班，不可再选！")
        XCTAssertTrue(GrabPolicy.isAlreadySelected(already))
        XCTAssertEqual(GrabPolicy.classify(already), .alreadySelected)

        XCTAssertFalse(GrabPolicy.isAlreadySelected(SelectCourseResponse(flag: "0", msg: "选课人数已满")))
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "选课人数已满")), .retry)
    }

    func testOnlyDocumentedCategoryLimitsGiveUp() {
        XCTAssertEqual(
            GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "超过体育分项本学期本专业最高选课门次限制，不可选！")),
            .giveUp
        )
        XCTAssertEqual(
            GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "超过通识选修课最高选课门次限制，不可选！")),
            .giveUp
        )
        // A broad "超过" match would incorrectly stop retrying other capacity errors.
        XCTAssertEqual(
            GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "选课人数超过教学班容量上限")),
            .retry
        )
    }

    func testNotOpenAndRateLimitPhrases() {
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "当前未开放选课")), .notOpen)
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "选课未开放，请稍后")), .notOpen)
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "选课频率过高，请稍后重试")), .rateLimited)
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "操作频繁，请稍后再试")), .rateLimited)
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: "系统繁忙")), .retry)
        XCTAssertEqual(GrabPolicy.classify(SelectCourseResponse(flag: "0", msg: nil)), .retry)
    }

    func testFiltersMatchEveryActiveCriterion() {
        let section = TestFixtures.section(doId: "do-1", teacher: "张三", time: "周一 3-4节")
        XCTAssertTrue(GrabFilters(teacher: nil, time: nil).matches(section))
        XCTAssertTrue(GrabFilters(teacher: "张", time: nil).matches(section))
        XCTAssertTrue(GrabFilters(teacher: nil, time: "周一").matches(section))
        XCTAssertTrue(GrabFilters(teacher: "张三", time: "3-4").matches(section))
        XCTAssertFalse(GrabFilters(teacher: "李四", time: nil).matches(section))
        XCTAssertFalse(GrabFilters(teacher: nil, time: "周二").matches(section))
        XCTAssertFalse(GrabFilters(teacher: "张三", time: "周二").matches(section))
        XCTAssertFalse(GrabFilters(teacher: nil, time: nil).isActive)
        XCTAssertTrue(GrabFilters(teacher: "张三", time: nil).isActive)
    }

    func testMatchingClassesNeverFallsBackWhenFiltered() {
        let course = TestFixtures.course(
            kchId: "kc-1",
            sections: [
                TestFixtures.section(doId: "a", teacher: "张三", time: "周一"),
                TestFixtures.section(doId: "b", teacher: "李四", time: "周二"),
                TestFixtures.section(doId: "c", teacher: "李四", time: "周三")
            ]
        )
        XCTAssertEqual(
            GrabPolicy.matchingClasses(in: course, filters: GrabFilters(teacher: nil, time: nil)).map(\.doId),
            ["a", "b", "c"]
        )
        XCTAssertEqual(
            GrabPolicy.matchingClasses(in: course, filters: GrabFilters(teacher: "李四", time: nil)).map(\.doId),
            ["b", "c"]
        )
        XCTAssertEqual(
            GrabPolicy.matchingClasses(in: course, filters: GrabFilters(teacher: "李四", time: "周三")).map(\.doId),
            ["c"]
        )
        XCTAssertTrue(
            GrabPolicy.matchingClasses(in: course, filters: GrabFilters(teacher: "王五", time: nil)).isEmpty
        )
    }

    func testErrorDispositionMapping() {
        let expected: [ElytraErrorKind: GrabErrorDisposition] = [
            .loginFailed: .loginExpired,
            .notyetStarted: .notOpen,
            .jxbNotFound: .noMatch,
            .network: .networkError,
            .missing: .fatal,
            .rsa: .fatal,
            .urlParseError: .fatal,
            .base64Decode: .fatal,
            .cookieError: .fatal
        ]
        for kind in ElytraErrorKind.allCases {
            let expectedDisposition = expected[kind]!
            XCTAssertEqual(GrabPolicy.classify(ElytraError(kind, "test")), expectedDisposition, "kind=\(kind)")
        }
    }
}

final class RetrySettingsTests: XCTestCase {
    func testBaseClampingAndPollingDelay() {
        XCTAssertEqual(RetrySettings(ms: -1).clampedBase, 100)
        XCTAssertEqual(RetrySettings(ms: 100).clampedBase, 100)
        XCTAssertEqual(RetrySettings(ms: 1350).clampedBase, 1350)
        XCTAssertEqual(RetrySettings(ms: 30_001).clampedBase, 30_000)
        XCTAssertEqual(RetrySettings(ms: 100).delayMilliseconds(reason: .polling, streak: 99), 100)
        XCTAssertEqual(RetrySettings(ms: 95).delayMilliseconds(reason: .polling, streak: 0), 100)
        XCTAssertEqual(RetrySettings(ms: 1_350).delayMilliseconds(reason: .polling, streak: 3), 1_350)
        XCTAssertEqual(RetrySettings(ms: 500_000).delayMilliseconds(reason: .polling, streak: 0), 30_000)
    }

    func testRateLimitBackoffUsesMinimumCapAndStreakExponent() {
        let settings = RetrySettings(ms: 100)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 0), 500)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 1), 500)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 2), 1_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 3), 2_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 4), 4_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 5), 5_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 50), 5_000)
    }

    func testNetworkBackoffUsesItsOwnMinimumAndCap() {
        let settings = RetrySettings(ms: 100)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 0), 1_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 1), 1_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 2), 2_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 3), 4_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 4), 8_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .network, streak: 9), 8_000)
    }

    func testBackoffWithLargeBaseAndEffectiveCap() {
        let settings = RetrySettings(ms: 1_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 1), 1_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 2), 2_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 3), 4_000)
        XCTAssertEqual(settings.delayMilliseconds(reason: .rateLimited, streak: 4), 5_000)
        XCTAssertEqual(RetrySettings.backoffDelay(base: 3_000, minimum: 500, cap: 5_000, streak: 1), 3_000)
        XCTAssertEqual(RetrySettings.backoffDelay(base: 3_000, minimum: 500, cap: 5_000, streak: 2), 5_000)
        // exponent is capped at 6, so even an enormous streak cannot overflow.
        XCTAssertEqual(RetrySettings.backoffDelay(base: 30_000, minimum: 500, cap: 5_000, streak: 999), 30_000)
    }

    func testKeywordTaskStateTrimsOptionalFilters() {
        let task = KeywordTaskState(keyword: "高等数学", teacher: "  张三 \n", time: "   ")
        XCTAssertEqual(task.teacher, "张三")
        XCTAssertNil(task.time)
        XCTAssertTrue(task.hasFilters)
        XCTAssertEqual(task.status, .pending)
        XCTAssertEqual(task.note, "")
        XCTAssertEqual(task.attempts, 0)
        XCTAssertEqual(task.retryReason, .polling)
        XCTAssertEqual(task.backoffStreak, 0)
        XCTAssertFalse(KeywordTaskState(keyword: "高数", teacher: " ", time: "\t").hasFilters)
        XCTAssertTrue(KeywordStatus.success.isSettled)
        XCTAssertTrue(KeywordStatus.giveUp.isSettled)
        XCTAssertFalse(KeywordStatus.failed.isSettled)
        XCTAssertFalse(KeywordStatus.running.isSettled)
        XCTAssertFalse(KeywordStatus.pending.isSettled)
    }
}

final class EndpointAndModelTests: XCTestCase {
    func testPresetEndpoints() {
        XCTAssertEqual(Endpoint.primary.url, "http://jw.lingnan.edu.cn")
        XCTAssertEqual(Endpoint.secondary.url, "http://10.10.10.19")
        XCTAssertEqual(Endpoint.presets.map(\.label), ["默认", "备用"])
        XCTAssertEqual(Endpoint.primary.id, Endpoint.primary.url)
    }

    func testNormalizesTrimmedHTTPAndHTTPSURLs() throws {
        XCTAssertEqual(try Endpoint.custom(" https://jw.example.edu.cn/ ").url, "https://jw.example.edu.cn")
        XCTAssertEqual(try Endpoint.custom("http://10.10.10.19///").url, "http://10.10.10.19")
        XCTAssertEqual(try Endpoint.custom("HTTP://JW.EXAMPLE.EDU.CN/base/").url, "HTTP://JW.EXAMPLE.EDU.CN/base")
        XCTAssertEqual(try Endpoint.custom("https://example.edu.cn:8443/jw").url, "https://example.edu.cn:8443/jw")
        XCTAssertEqual(try Endpoint.normalizedURLString("http://127.0.0.1:8080/"), "http://127.0.0.1:8080")
        let custom = try Endpoint.custom("https://example.edu.cn/jw/")
        XCTAssertEqual(custom.label, "自定义")
        XCTAssertEqual(custom.id, "https://example.edu.cn/jw")
    }

    func testRejectsEmptyAndInvalidEndpoints() {
        XCTAssertThrowsError(try Endpoint.custom("   ")) { error in
            XCTAssertEqual(error as? EndpointValidationError, .empty)
        }
        for raw in [
            "ftp://example.edu.cn",
            "example.edu.cn",
            "http://",
            "https://example.edu.cn/jw?term=1",
            "https://example.edu.cn/jw#section"
        ] {
            XCTAssertThrowsError(try Endpoint.custom(raw), "raw=\(raw)") { error in
                XCTAssertEqual(error as? EndpointValidationError, .invalid, "raw=\(raw)")
            }
        }
    }

    func testCourseAndSectionIdentityIncludeContext() {
        let first = Course(xkkzId: "x1", kchId: "kc", jxb: [])
        let second = Course(xkkzId: "x2", kchId: "kc", jxb: [])
        XCTAssertNotEqual(first.id, second.id)
        let a = TestFixtures.section(doId: "do", jxbId: "jxb")
        let b = TestFixtures.section(doId: "other", jxbId: "jxb")
        let c = TestFixtures.section(doId: "do", jxbId: "other")
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertNotEqual(a.id, c.id)
    }

    func testSelectionResponseDecodingAndSuccessFlag() throws {
        let success = try JSONDecoder().decode(
            SelectCourseResponse.self,
            from: Data(#"{"flag":"1","msg":"ok"}"#.utf8)
        )
        XCTAssertTrue(success.isSuccess)
        XCTAssertEqual(success.msg, "ok")

        let failure = try JSONDecoder().decode(
            SelectCourseResponse.self,
            from: Data(#"{"flag":"0"}"#.utf8)
        )
        XCTAssertFalse(failure.isSuccess)
        XCTAssertNil(failure.msg)
        XCTAssertEqual(SelectCourseResponse(flag: "true", msg: nil).isSuccess, false)
    }

    func testSelectCourseResponseIsEquatable() {
        XCTAssertEqual(
            SelectCourseResponse(flag: "0", msg: "繁忙"),
            SelectCourseResponse(flag: "0", msg: "繁忙")
        )
        XCTAssertNotEqual(
            SelectCourseResponse(flag: "0", msg: "繁忙"),
            SelectCourseResponse(flag: "1", msg: nil)
        )
    }
}
