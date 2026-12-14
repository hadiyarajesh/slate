import Foundation

public enum AppInfo {
    public static var name: String {
        let info = Bundle.main.infoDictionary
        return info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? "Slate"
    }

    /// The project's home: its README is the user guide, releases carry the notes, issues take reports.
    public static let repository = URL(string: "https://github.com/hadiyarajesh/slate")!
    public static var helpURL: URL { repository.appending(path: "blob/main/README.md") }
    public static var releasesURL: URL { repository.appending(path: "releases") }
    public static var newIssueURL: URL { repository.appending(path: "issues/new") }

    public static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }
}
