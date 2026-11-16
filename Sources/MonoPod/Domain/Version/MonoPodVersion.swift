import Foundation

public enum MonoPodVersion {
    public static let current: String = "0.0.1"
    public static let appVersion: String = current
    public static let build: String = "1"

    public static var displayString: String {
        "MonoPod v\(current)"
    }
}
