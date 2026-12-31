import Foundation

/// Runs a long-lived child that cannot outlive this process. A plain `Process`
/// child keeps running after the app crashes (an orphaned 4K ffmpeg encode);
/// here a small shell supervisor holds the read end of a pipe and kills the
/// child when the write end closes, which the kernel does however we exit.
/// A child that ignores the polite TERM is force-killed 5s later.
final class ParentBoundProcess {
    private let process = Process()
    private let pipe = Pipe()

    private static let supervisor = """
    exec 3<&0
    "$@" </dev/null 3<&- &
    child=$!
    { read -r _ <&3; kill "$child"; sleep 5; kill -9 "$child"; } 2>/dev/null &
    watcher=$!
    exec 3<&-
    wait "$child"
    status=$?
    kill "$watcher" 2>/dev/null
    exit "$status"
    """

    init(executable: String, arguments: [String]) {
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.supervisor, "sh", executable] + arguments
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
    }

    func run() throws { try process.run() }

    /// Test hook: does what the kernel does when the app dies. Kills the child.
    func closeParentEnd() { try? pipe.fileHandleForWriting.close() }

    func waitForExit() -> Int32 {
        process.waitUntilExit()
        return process.terminationStatus
    }
}
