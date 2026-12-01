import CryptoKit
import Foundation

/// One Home Screen icon in the profile.
struct WebClipSpec: Sendable, Equatable {
    /// Icon index in the pack (0..<24); keeps the payload identifier stable across reinstalls.
    let slot: Int
    let label: String
    let iconPNG: Data
    /// Opens the app (its URL scheme). It is also what iOS uses when it ignores the bundle key.
    let url: URL
    let bundleID: String
}

enum IconThemeProfileError: Error, Equatable {
    case noClips
    case duplicateSlot(Int)
    case notPNG(slot: Int)
    case iconTooLarge(slot: Int)
    case profileTooLarge(bytes: Int)
}

/// Builds an unsigned configuration profile of web clips. Pure: same input, same bytes.
struct IconThemeProfileBuilder: Sendable {
    static let profileIdentifier = "com.screenmotion.studio.icontheme"
    /// Apple recommends icons no larger than 400 x 400 pixels.
    static let maxIconPixels = 400
    static let maxIconBytes = 1_000_000
    /// Conservative cap for a profile served to Safari and parsed by Settings.
    static let maxProfileBytes = 5_000_000

    struct Text: Sendable {
        var displayName: String
        var description: String
        var consent: String
        var organization = "ScreenMotion"
    }

    /// `TargetApplicationBundleIdentifier` is documented as honoured only for MDM installs
    /// (see docs/qa/icon-theme-profile.md); one switch drops it if a device rejects the profile.
    var includeTargetBundleIdentifier = true

    func build(clips: [WebClipSpec], text: Text) throws -> Data {
        guard !clips.isEmpty else { throw IconThemeProfileError.noClips }
        var slots = Set<Int>()
        for clip in clips {
            guard slots.insert(clip.slot).inserted else { throw IconThemeProfileError.duplicateSlot(clip.slot) }
            guard let size = Self.pngSize(clip.iconPNG) else { throw IconThemeProfileError.notPNG(slot: clip.slot) }
            if size.width > Self.maxIconPixels || size.height > Self.maxIconPixels || clip.iconPNG.count > Self.maxIconBytes {
                throw IconThemeProfileError.iconTooLarge(slot: clip.slot)
            }
        }
        let payloads: [[String: Any]] = clips.sorted { $0.slot < $1.slot }.map(payload)
        let profile: [String: Any] = [
            "PayloadContent": payloads,
            "PayloadDisplayName": text.displayName,
            "PayloadDescription": text.description,
            "PayloadOrganization": text.organization,
            "PayloadIdentifier": Self.profileIdentifier,
            "PayloadUUID": Self.uuid(Self.profileIdentifier),
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadRemovalDisallowed": false,
            "ConsentText": ["default": text.consent],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
        guard data.count <= Self.maxProfileBytes else { throw IconThemeProfileError.profileTooLarge(bytes: data.count) }
        return data
    }

    private func payload(_ clip: WebClipSpec) -> [String: Any] {
        let identifier = Self.clipIdentifier(slot: clip.slot)
        var payload: [String: Any] = [
            "PayloadType": "com.apple.webClip.managed",
            "PayloadVersion": 1,
            "PayloadIdentifier": identifier,
            "PayloadUUID": Self.uuid(identifier),
            "PayloadDisplayName": clip.label,
            "Label": clip.label,
            "URL": clip.url.absoluteString,
            "Icon": clip.iconPNG,
            "Precomposed": true,
            "IgnoreManifestScope": false,
        ]
        if includeTargetBundleIdentifier { payload["TargetApplicationBundleIdentifier"] = clip.bundleID }
        return payload
    }

    static func clipIdentifier(slot: Int) -> String { "\(profileIdentifier).clip.\(slot)" }

    /// Name-based (version 5) UUID so a reinstall carries the same identifiers.
    static func uuid(_ name: String) -> String {
        var digest = Array(Insecure.SHA1.hash(data: Data(name.utf8)).prefix(16))
        digest[6] = (digest[6] & 0x0F) | 0x50
        digest[8] = (digest[8] & 0x3F) | 0x80
        let hex = digest.map { String(format: "%02X", $0) }.joined()
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4), hex.dropFirst(16).prefix(4), hex.dropFirst(20)]
        return parts.joined(separator: "-")
    }

    /// Width and height from the PNG header, or `nil` when the data is not a PNG.
    static func pngSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(24))
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard bytes.count == 24, Array(bytes[0..<8]) == signature, Array(bytes[12..<16]) == Array("IHDR".utf8) else { return nil }
        func int(_ offset: Int) -> Int { bytes[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) } }
        return (int(16), int(20))
    }
}
