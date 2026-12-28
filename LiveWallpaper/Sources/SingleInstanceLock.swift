import Foundation

/// Advisory lock held for the process lifetime so a second copy of the app
/// (login item + manual launch, or a rebuilt bundle opened while the old one
/// runs) exits instead of adding another decode pipeline. The kernel releases
/// it when the process dies, so a crash never leaves a stale lock.
final class SingleInstanceLock {
    enum Outcome {
        case acquired(SingleInstanceLock)
        case heldByAnother
        /// The lock itself is unusable (permissions, disk, file system). This
        /// says nothing about another instance, so it must not block launch.
        case unavailable(errno: Int32)
    }

    private let fd: Int32

    private init(fd: Int32) { self.fd = fd }

    deinit { close(fd) }

    static func acquire(path: String) -> Outcome {
        // O_CLOEXEC: a child process must not inherit (and so prolong) the lock.
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return .unavailable(errno: errno) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(fd)
            return code == EWOULDBLOCK ? .heldByAnother : .unavailable(errno: code)
        }
        return .acquired(SingleInstanceLock(fd: fd))
    }
}
