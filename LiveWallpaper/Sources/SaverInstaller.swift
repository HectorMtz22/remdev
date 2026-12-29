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

    /// Copies beside the destination, then swaps atomically: at every moment
    /// either the old or the new saver is installed. (Plain rename can't
    /// replace a non-empty directory.)
    static func install(bundled: String, to destination: String) throws {
        let fm = FileManager.default
        let stagingPrefix = destination + ".livewallpaper-"
        removeLeftovers(prefix: stagingPrefix)
        // Unique: a leftover that can't be deleted must not block upgrades
        let staging = stagingPrefix + UUID().uuidString
        // After a swap this is the old bundle
        defer { try? fm.removeItem(atPath: staging) }
        try fm.copyItem(atPath: bundled, toPath: staging)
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
