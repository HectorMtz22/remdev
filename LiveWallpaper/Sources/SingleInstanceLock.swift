import Foundation

/// Advisory lock held for the process lifetime so a second copy of the app
/// (login item + manual launch, or a rebuilt bundle opened while the old one
/// runs) exits instead of adding another decode pipeline. The kernel releases
/// it when the process dies, so a crash never leaves a stale lock.
final class SingleInstanceLock {
    private let fd: Int32

    /// Returns nil when another holder has the lock.
    init?(path: String) {
        // O_CLOEXEC: a child process must not inherit (and so prolong) the lock.
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return nil
        }
        self.fd = fd
    }

    deinit { close(fd) }
}
