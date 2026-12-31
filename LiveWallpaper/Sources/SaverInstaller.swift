import Foundation

/// Installs the bundled screen saver, replacing an older installed copy so
/// fixes to it reach Macs that already have one. Bump CFBundleVersion in
/// LiveLockscreen/Resources/Info.plist whenever the saver changes.
enum SaverInstaller {
    static func needsInstall(bundled: String, installed: String) -> Bool {
        guard FileManager.default.fileExists(atPath: installed) else { return true }
        // Unreadable bundled copy: don't replace a saver with a suspect one.
        // Unreadable installed copy: it's damaged, so replace it.
        guard let new = version(of: bundled) else { return false }
        guard let old = version(of: installed) else { return true }
        return old.compare(new, options: .numeric) == .orderedAscending
    }

    /// Makes the installed saver play `video`, moving it to the bundled version
    /// if that is newer. The new copy is complete and signed before it replaces
    /// the installed one, so any failure leaves the working saver in place.
    static func update(bundled: String?, installed: String, video: String,
                       codesign: String = "/usr/bin/codesign") throws {
        let source: String
        if let bundled, needsInstall(bundled: bundled, installed: installed) {
            source = bundled
        } else if FileManager.default.fileExists(atPath: installed) {
            source = installed
        } else {
            throw UpdateError.bundledSaverMissing
        }
        try install(bundled: source, to: installed) { staging in
            try setVideo(video, in: staging)
            try sign(staging, with: codesign)
        }
    }

    private static func setVideo(_ video: String, in saver: String) throws {
        let fm = FileManager.default
        let resources = saver + "/Contents/Resources"
        try fm.createDirectory(atPath: resources, withIntermediateDirectories: true)
        for name in ["video.mp4", "video.mov"] {
            try? fm.removeItem(atPath: resources + "/" + name)
        }
        try fm.copyItem(atPath: video, toPath: resources + "/video." + (video as NSString).pathExtension)
    }

    private static func sign(_ saver: String, with codesign: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: codesign)
        process.arguments = ["--force", "--deep", "--sign", "-", saver]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError.signingFailed(process.terminationStatus)
        }
    }

    enum UpdateError: LocalizedError {
        case bundledSaverMissing
        case signingFailed(Int32)

        var errorDescription: String? {
            switch self {
            case .bundledSaverMissing:
                return "LiveLockscreen.saver was not found in the app bundle. Rebuild the app."
            case .signingFailed(let status):
                return "codesign exited with code \(status)."
            }
        }
    }

    /// Copies beside the destination, lets `prepare` finish the copy, then
    /// swaps atomically: at every moment either the old or the new saver is
    /// installed. (Plain rename can't replace a non-empty directory.)
    static func install(bundled: String, to destination: String,
                        prepare: (_ staging: String) throws -> Void = { _ in }) throws {
        let fm = FileManager.default
        let stagingPrefix = destination + ".livewallpaper-"
        removeLeftovers(prefix: stagingPrefix)
        // Unique: a leftover that can't be deleted must not block upgrades
        let staging = stagingPrefix + UUID().uuidString
        // After a swap this is the old bundle
        defer { try? fm.removeItem(atPath: staging) }
        try fm.copyItem(atPath: bundled, toPath: staging)
        try prepare(staging)
        let flags = fm.fileExists(atPath: destination) ? RENAME_SWAP : RENAME_EXCL
        guard renamex_np(staging, destination, UInt32(flags)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Best effort: staging copies from interrupted runs, old bundles that
    /// couldn't be deleted after a swap.
    private static func removeLeftovers(prefix: String) {
        let fm = FileManager.default
        let parent = (prefix as NSString).deletingLastPathComponent
        let namePrefix = (prefix as NSString).lastPathComponent
        for name in (try? fm.contentsOfDirectory(atPath: parent)) ?? []
        where name.hasPrefix(namePrefix) {
            try? fm.removeItem(atPath: parent + "/" + name)
        }
    }

    private static func version(of bundle: String) -> String? {
        // Read the plist directly: Bundle caches by path across a replacement.
        guard let data = FileManager.default.contents(atPath: bundle + "/Contents/Info.plist"),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
                as? [String: Any]
        else { return nil }
        return plist["CFBundleVersion"] as? String
    }
}
