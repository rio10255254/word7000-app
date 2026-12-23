import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Word7000Core

final class CloudAITests: XCTestCase {
    final class FakeTransport: HTTPTransport, @unchecked Sendable {
        var responses: [(String, Int)]
        var requests: [URLRequest] = []
        init(_ responses: [(String, Int)]) { self.responses = responses }
        func send(_ request: URLRequest) async throws -> (Data, Int) {
            requests.append(request)
            let (body, status) = responses.removeFirst()
            return (Data(body.utf8), status)
        }
    }

    let config = SupabaseConfig(url: "https://abcdefgh.supabase.co", key: "sb_publishable_x")!
    let session = try! JSONDecoder().decode(AuthSession.self, from: Data(
        #"{"access_token":"a1","refresh_token":"r1","expires_in":3600,"user":{"id":"u1","is_anonymous":true}}"#.utf8))

    func testSendsTheTaskWithTheLearnersSessionAndDecodesTheResult() async throws {
        let transport = FakeTransport([(#"{"result":{"explanation":"run 是跑","memoryTip":"想像跑步"},"model":"claude-haiku-5-5","effort":"low"}"#, 200)])
        let reply = try await SupabaseClient(config: config, transport: transport)
            .runAI(.quizWhy, input: ["word": .string("run")], session: session, as: CloudAI.QuizExplanation.self)
        XCTAssertEqual(reply, CloudAI.QuizExplanation(explanation: "run 是跑", memoryTip: "想像跑步"))
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://abcdefgh.supabase.co/functions/v1/ai")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer a1")
        XCTAssertEqual(request.timeoutInterval, CloudAI.timeout)
        let body = try JSONDecoder().decode([String: JSONValue].self, from: XCTUnwrap(request.httpBody))
        XCTAssertEqual(body["task"], .string("quizWhy"))
        XCTAssertEqual(body["input"], .object(["word": .string("run")]))
        XCTAssertEqual(body["consent"], .string("anthropic"))
    }

    func testCoachFeedbackDecodesFromTheServerShape() async throws {
        let json = #"{"result":{"rewrite":"I practice every day.","tip":"很好","followUp":"Why?","corrections":[{"original":"everyday","replacement":"every day","reason":"副詞要分開"}]}}"#
        let feedback = try await SupabaseClient(config: config, transport: FakeTransport([(json, 200)]))
            .runAI(.coach, input: [:], session: session, as: SpeakingCoach.Feedback.self)
        XCTAssertEqual(feedback.corrections.first?.replacement, "every day")
    }

    func testSendsThePlusProofAndReportsTodaysUsage() async throws {
        let transport = FakeTransport([(#"{"result":{"explanation":"x","memoryTip":"y"},"model":"claude-haiku-5-5","effort":"medium","tier":"plus","limit":100,"remaining":87}"#, 200)])
        let reply = try await SupabaseClient(config: config, transport: transport)
            .runAI(.quizWhy, input: [:], session: session, entitlement: "header.payload.sig", as: CloudAI.QuizExplanation.self)
        XCTAssertEqual(reply.usage, CloudAI.Usage(tier: .plus, limit: 100, remaining: 87))
        XCTAssertTrue(reply.usage?.tier.usesDeeperReasoning == true)
        let body = try JSONDecoder().decode([String: JSONValue].self, from: XCTUnwrap(transport.requests.first?.httpBody))
        XCTAssertEqual(body["entitlement"], .string("header.payload.sig"))
    }

    func testOlderRepliesWithoutUsageStillDecode() async throws {
        let reply = try await SupabaseClient(config: config, transport: FakeTransport([(#"{"result":{"explanation":"x","memoryTip":"y"}}"#, 200)]))
            .runAI(.quizWhy, input: [:], session: session, entitlement: nil, as: CloudAI.QuizExplanation.self)
        XCTAssertNil(reply.usage)
        XCTAssertFalse(CloudAI.Tier.free.usesDeeperReasoning)
    }

    func testTheCatsChatKeepsOnlyOfferedWordsAndRealDates() throws {
        let reply = CloudAI.ChatReply(
            reply: "  好啦考你。 ", practiceWordIds: ["w1", "w9", "w1", "w2"],
            memory: .init(examDate: "2027/01/16", goal: "學測 15 級分", nickname: "", note: ""))
        let cleaned = try reply.cleaned(allowedIds: ["w1", "w2"])
        XCTAssertEqual(cleaned.reply, "好啦考你。")
        XCTAssertEqual(cleaned.practiceWordIds, ["w1", "w2"])
        XCTAssertEqual(cleaned.memory.examDate, "")
        XCTAssertEqual(cleaned.memory.goal, "學測 15 級分")
        XCTAssertEqual(try CloudAI.ChatReply(reply: "x", practiceWordIds: [], memory: .init(examDate: "2027-01-16"))
            .cleaned(allowedIds: []).memory.examDate, "2027-01-16")
        XCTAssertThrowsError(try CloudAI.ChatReply(reply: " ", practiceWordIds: [], memory: .init()).cleaned(allowedIds: []))
        XCTAssertEqual(CloudAI.LinePack(greeting: ["", "嗨"], right: [], wrong: [], done: [], nudge: []).cleaned().greeting, ["嗨"])
        XCTAssertThrowsError(try CloudAI.Verdict(verdict: "", tip: "x").cleaned())
    }

    func testMapsServerErrorsToFallbackDecisions() async {
        let cases: [(String, Int, CloudAI.Failure)] = [
            (#"{"error":"quota"}"#, 429, .quota),
            (#"{"error":"busy","retryAfter":3}"#, 429, .busy),
            (#"{"error":"plus_required"}"#, 403, .plusRequired),
            (#"{"error":"invalid_input"}"#, 400, .invalidInput),
            (#"{"error":"unauthorized"}"#, 401, .signInRequired),
            (#"{"error":"unavailable"}"#, 503, .unavailable),
            ("not json", 502, .unavailable),
            (#"{"unexpected":true}"#, 200, .unavailable),
        ]
        for (body, status, expected) in cases {
            do {
                _ = try await SupabaseClient(config: config, transport: FakeTransport([(body, status)]))
                    .runAI(.explain, input: [:], session: session, as: CloudAI.Explanation.self)
                XCTFail("\(status) should fail")
            } catch {
                XCTAssertEqual(error as? CloudAI.Failure, expected, body)
            }
        }
    }

    func testInsightsDecodeAndTrimLongLists() async throws {
        let json = #"{"result":{"headline":" 很穩定 ","summary":"這週每天都有學。","strengths":["a","","b","c","d"],"focusWords":[{"word":"abandon","tip":"想成放棄"},{"word":"","tip":"x"}],"plan":["1","2","3","4","5"]},"tier":"free","limit":20,"remaining":19}"#
        let reply = try await SupabaseClient(config: config, transport: FakeTransport([(json, 200)]))
            .runAI(.insights, input: [:], session: session, entitlement: nil, as: CloudAI.Insights.self)
        let insights = try reply.value.cleaned()
        XCTAssertEqual(insights.headline, "很穩定")
        XCTAssertEqual(insights.strengths, ["a", "b", "c"])
        XCTAssertEqual(insights.focusWords, [.init(word: "abandon", tip: "想成放棄")])
        XCTAssertEqual(insights.plan.count, 4)
        XCTAssertEqual(reply.usage?.remaining, 19)
        XCTAssertThrowsError(try CloudAI.Insights(headline: "", summary: "x", strengths: [], focusWords: [], plan: []).cleaned())
    }

    func testAnswersToALearnersQuestionKeepTwoExamplesAndNoneOffTopic() async throws {
        let json = #"{"result":{"onTopic":true,"answer":" abandon 是完全丟下不管。 ","examples":[{"sentence":"They abandoned the car.","translation":"他們丟下車子。"},{"sentence":" ","translation":"x"},{"sentence":"B","translation":"b"},{"sentence":"C","translation":"c"}]}}"#
        let transport = FakeTransport([(json, 200)])
        let answer = try await SupabaseClient(config: config, transport: transport)
            .runAI(.ask, input: ["question": .string("abandon 和 give up 的差別？")], session: session, as: CloudAI.Answer.self).cleaned()
        XCTAssertEqual(answer.answer, "abandon 是完全丟下不管。")
        XCTAssertEqual(answer.examples.map(\.sentence), ["They abandoned the car.", "B"])
        let body = try JSONDecoder().decode([String: JSONValue].self, from: XCTUnwrap(transport.requests.first?.httpBody))
        XCTAssertEqual(body["task"], .string("ask"))
        let offTopic = try CloudAI.Answer(onTopic: false, answer: "我可以幫你了解這個字。", examples: [.init(sentence: "A", translation: "a")]).cleaned()
        XCTAssertTrue(offTopic.examples.isEmpty)
        XCTAssertThrowsError(try CloudAI.Answer(onTopic: true, answer: " ", examples: []).cleaned())
    }

    func testCleaningCapsListsAndRejectsAnEmptyExplanation() throws {
        let long = String(repeating: "字", count: 500)
        let explanation = CloudAI.Explanation(summary: " 意思 ", usage: long, collocations: ["a", "", "b", "c", "d", "e", "f"],
                                              examples: (0..<5).map { .init(sentence: "S\($0)", translation: "T\($0)") } + [.init(sentence: " ", translation: "x")],
                                              pitfall: "", memoryTip: "")
        let cleaned = try explanation.cleaned()
        XCTAssertEqual(cleaned.summary, "意思")
        XCTAssertEqual(cleaned.usage.count, 360)
        XCTAssertEqual(cleaned.collocations, ["a", "b", "c", "d", "e"])
        XCTAssertEqual(cleaned.examples.count, 3)
        XCTAssertThrowsError(try CloudAI.Explanation(summary: " ", usage: "", collocations: [], examples: [], pitfall: "", memoryTip: "").cleaned())
        XCTAssertThrowsError(try CloudAI.QuizExplanation(explanation: "", memoryTip: "x").cleaned())
    }

    func testAReactionIsShortNoQuestionAndInThePractisedLanguage() {
        func cleaned(_ said: String, _ meaning: String = "", _ mode: ConversationPromptMode = .english) -> String? {
            CloudAI.Reaction(reaction: said, translation: meaning).cleaned(mode: mode)?.reaction
        }
        XCTAssertEqual(cleaned("  Good choice! ", "好選擇！"), "Good choice!")
        XCTAssertEqual(cleaned("好，沒問題。", "Sure.", .chinese), "好，沒問題。")
        XCTAssertNil(cleaned(""))
        XCTAssertNil(cleaned("What size?"))
        XCTAssertNil(cleaned("好的。"))
        XCTAssertNil(cleaned("Sure.", "", .chinese))
        XCTAssertNil(cleaned(String(repeating: "word ", count: 40)))
    }
}
