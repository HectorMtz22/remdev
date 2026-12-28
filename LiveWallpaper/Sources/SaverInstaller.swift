import Foundation

/// Installs the bundled screen saver, replacing an older installed copy so
/// fixes to it reach Macs that already have one. Bump CFBundleVersion in
/// LiveLockscreen/Resources/Info.plist whenever the saver changes.
enum SaverInstaller {
    static func needsInstall(bundled: String, installed: String) -> Bool {
        guard FileManager.default.fileExists(atPath: installed) else { return true }
        guard let new = version(of: bundled) else { return false }
        guard let old = version(of: installed) else { return true }
        return old.compare(new, options: .numeric) == .orderedAscending
    }

    /// Copies beside the destination first: a failed copy keeps the old saver.
    static func install(bundled: String, to destination: String) throws {
        let fm = FileManager.default
        let staging = destination + ".livewallpaper-tmp"
        try? fm.removeItem(atPath: staging)
        do {
            try fm.copyItem(atPath: bundled, toPath: staging)
            if fm.fileExists(atPath: destination) {
                try fm.removeItem(atPath: destination)
            }
            try fm.moveItem(atPath: staging, toPath: destination)
        } catch {
            try? fm.removeItem(atPath: staging)
            throw error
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
