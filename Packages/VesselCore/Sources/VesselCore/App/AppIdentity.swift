import Foundation

/// The single source of truth for the product's name and identifiers.
/// Rename the app by changing `name` here (and `PRODUCT_NAME` in project.yml).
public enum AppIdentity {
    public static let name = "VESSEL"
    public static let bundleIdentifier = "com.hasidesigns.vessel"
    public static let tagline = "Your Windows games. On your Mac. Beautifully."
    public static let repositoryURL = URL(string: "https://github.com/HASI-desings/VESSEL")
    public static let userAgent = "\(name)/1.0 (macOS)"
}
