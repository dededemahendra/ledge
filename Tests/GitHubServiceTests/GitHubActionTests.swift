import Foundation
import Testing
@testable import GitHubService

private func pr(_ state: CheckState?, ready: Bool = false, links: [String] = []) -> GitHubPR {
    GitHubPR(id: "P", number: 5, title: "T", url: URL(string: "https://github.com/o/web/pull/5")!, repo: "web", headSHA: "abc",
             checks: state.map { GitHubChecks(state: $0, failedURLs: links.compactMap(URL.init(string:))) },
             fullName: "o/web", isReadyToMerge: ready, mergeMethod: "SQUASH")
}

private func snapshot(_ prs: [GitHubPR]) -> GitHubSnapshot {
    GitHubSnapshot(login: "me", takenAt: Date(), mine: prs, mineTotal: prs.count, requested: [], requestedTotal: 0, runs: [], departed: [])
}

@Test func onlyThisRepositorysActionsRunsAreRunAgain() {
    let links = ["https://github.com/o/web/actions/runs/12/job/3", "https://github.com/O/Web/actions/runs/12/job/4",
                 "https://github.com/o/web/actions/runs/9", "https://github.com/x/web/actions/runs/7/job/1",
                 "https://ci.example.com/o/web/actions/runs/8", "https://github.com/o/web/runs/6"]
    #expect(GitHubAction(pr(.failed, links: links)) == .rerun(repo: "o/web", runs: [9, 12]))
    #expect(GitHubAction(pr(.failed, links: ["https://ci.example.com/1"])) == nil)
}

@Test func onlyAGreenPRGitHubCallsReadyIsMerged() {
    let merge = GitHubAction.merge(pr: "P", head: "abc", method: "SQUASH")
    #expect(GitHubAction(pr(.passed, ready: true)) == merge)
    #expect(GitHubAction(pr(.passed)) == nil)
    #expect(GitHubAction(pr(nil, ready: true)) == nil, "no checks is not green")
    #expect(GitHubAction(pr(.pending, ready: true)) == nil)
    #expect(GitHubPanelRows.make(snapshot([pr(.passed, ready: true)])).hero == nil, "off: green PRs are no activity")
    let hero = GitHubPanelRows.make(snapshot([pr(.passed, ready: true)]), actions: true).hero
    #expect(hero?.kind == .ready && hero?.action == merge)
}

@Test func aRefusedMergeIsA200WithErrors() {
    #expect(GitHubQuery.decodeMerge(Data(#"{"data":{"mergePullRequest":{"pullRequest":{"merged":true}}}}"#.utf8)))
    #expect(!GitHubQuery.decodeMerge(Data(#"{"data":{"mergePullRequest":null},"errors":[{"message":"Head branch was modified"}]}"#.utf8)))
}

@Test func theRequestsAreWhatGitHubAsksFor() async throws {
    nonisolated(unsafe) var seen: [URLRequest] = []
    let client = GitHubClient(token: "t", userAgent: "Ledge", fetch: { request in
        seen.append(request)
        let isGraph = request.url?.path() == "/graphql"
        return (Data(#"{"data":{"mergePullRequest":{"pullRequest":{"merged":true}}}}"#.utf8),
                HTTPURLResponse(url: request.url!, statusCode: isGraph ? 200 : 201, httpVersion: nil, headerFields: nil)!)
    })
    #expect(await client.perform(.rerun(repo: "o/web", runs: [9]), now: Date()))
    #expect(seen.last?.url?.absoluteString == "https://api.github.com/repos/o/web/actions/runs/9/rerun-failed-jobs")
    #expect(seen.last?.httpMethod == "POST")
    #expect(await client.perform(.merge(pr: "P", head: "abc", method: "SQUASH"), now: Date()))
    let body = try #require(seen.last?.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    #expect(body["variables"] as? [String: String] == ["id": "P", "head": "abc", "method": "SQUASH"])
}
