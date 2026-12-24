import Foundation

/// Puts the cached lock-screen video in place of the system aerial, but only
/// when the target isn't already that video. Wake and unlock fire several
/// signals each; re-copying a large file and restarting WallpaperAgent on
/// every one of them respawned the agent and its extensions repeatedly.
enum AerialSync {
    /// Returns true when the target was replaced (WallpaperAgent needs a restart).
    static func sync(cache: String, target: String) -> Bool {
        guard let source = fingerprint(cache), source != fingerprint(target) else { return false }
        // Copy beside the target, then swap: a failed copy keeps the target.
        let staging = target + ".livewallpaper-tmp"
        try? FileManager.default.removeItem(atPath: staging)
        do {
            try FileManager.default.copyItem(atPath: cache, toPath: staging)
        } catch {
            NSLog("AerialSync: copy failed: \(error)")
            try? FileManager.default.removeItem(atPath: staging)
            return false
        }
        guard rename(staging, target) == 0 else {
            try? FileManager.default.removeItem(atPath: staging)
            return false
        }
        return true
    }

    private struct Fingerprint: Equatable {
        let size: UInt64
        let modified: Date
    }

    /// Size + modification date; copyItem preserves the latter.
    private static func fingerprint(_ path: String) -> Fingerprint? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? UInt64,
              let modified = attributes[.modificationDate] as? Date
        else { return nil }
        return Fingerprint(size: size, modified: modified)
    }
}
