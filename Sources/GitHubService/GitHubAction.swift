import Foundation

/// What the card's one button does on GitHub (2027-01-02): the only requests
/// of Ledge's that change anything there, and only on a click.
public enum GitHubAction: Sendable, Equatable {
    /// The failed jobs of these Actions runs, again.
    case rerun(repo: String, runs: [Int])
    /// This PR, only while its last commit is still `head`, the way the
    /// repository merges by default.
    case merge(pr: String, head: String, method: String)

    /// Re-run for failed checks of Actions, merge for a PR GitHub
    /// calls ready whose checks passed (one with no checks is not green).
    init?(_ pr: GitHubPR) {
        if let checks = pr.checks, checks.state == .failed {
            let runs = Set(checks.failedURLs.compactMap { Self.run(in: $0, of: pr.fullName) }).sorted()
            guard !runs.isEmpty else { return nil }
            self = .rerun(repo: pr.fullName, runs: runs)
        } else if pr.isReadyToMerge, pr.checks?.state == .passed,
                  let head = pr.headSHA, let method = pr.mergeMethod {
            self = .merge(pr: pr.id, head: head, method: method)
        } else {
            return nil
        }
    }

    /// The run behind a check's link, if it is one of this repository's:
    /// other services put their own links there.
    static func run(in url: URL, of repo: String) -> Int? {
        let parts = url.path().split(separator: "/").map(String.init)
        guard url.scheme == "https", url.host() == "github.com", parts.count >= 5,
              "\(parts[0])/\(parts[1])".lowercased() == repo.lowercased(),
              parts[2] == "actions", parts[3] == "runs", let id = Int(parts[4]), id > 0 else { return nil }
        return id
    }
}
