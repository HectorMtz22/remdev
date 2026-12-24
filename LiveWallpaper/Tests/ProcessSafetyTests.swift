import XCTest
@testable import PlaybackCoordinator

final class ProcessSafetyTests: XCTestCase {
    private var dir: URL!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProcessSafetyTests-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
        super.tearDown()
    }

    // MARK: - SingleInstanceLock

    func testSecondInstanceCannotAcquireLock() {
        let path = dir.appendingPathComponent("lock").path
        let first = SingleInstanceLock(path: path)
        XCTAssertNotNil(first)
        XCTAssertNil(SingleInstanceLock(path: path))
        withExtendedLifetime(first) {}
    }

    func testLockIsAvailableAgainAfterHolderGoesAway() {
        let path = dir.appendingPathComponent("lock").path
        var first = SingleInstanceLock(path: path)
        XCTAssertNotNil(first)
        first = nil
        XCTAssertNotNil(SingleInstanceLock(path: path))
    }

    // MARK: - AerialSync

    private func write(_ text: String, _ name: String) -> String {
        let path = dir.appendingPathComponent(name).path
        try! text.write(toFile: path, atomically: true, encoding: .utf8)
        return path
    }

    func testSyncCopiesWhenTargetDiffersThenSkipsWhenUnchanged() {
        let cache = write("custom video", "cache.mov")
        let target = write("original aerial", "target.mov")
        XCTAssertTrue(AerialSync.sync(cache: cache, target: target))
        XCTAssertEqual(try String(contentsOfFile: target, encoding: .utf8), "custom video")
        XCTAssertFalse(AerialSync.sync(cache: cache, target: target))
    }

    func testSyncCopiesAgainAfterSystemRestoresOriginal() {
        let cache = write("custom video", "cache.mov")
        let target = write("original aerial", "target.mov")
        XCTAssertTrue(AerialSync.sync(cache: cache, target: target))
        _ = write("original aerial", "target.mov")
        XCTAssertTrue(AerialSync.sync(cache: cache, target: target))
    }

    func testSyncWithMissingCacheKeepsTarget() {
        let target = write("original aerial", "target.mov")
        XCTAssertFalse(AerialSync.sync(cache: dir.path + "/missing.mov", target: target))
        XCTAssertEqual(try String(contentsOfFile: target, encoding: .utf8), "original aerial")
    }

    // MARK: - ParentBoundProcess

    func testChildIsKilledWhenParentEndOfPipeCloses() {
        // `exec` keeps the PID the script reports.
        let pidFile = dir.appendingPathComponent("pid").path
        let child = ParentBoundProcess(
            executable: "/bin/sh",
            arguments: ["-c", "echo $$ > '\(pidFile)'; exec sleep 30"]
        )
        try! child.run()
        Thread.sleep(forTimeInterval: 0.5)
        let pid = pid_t(try! String(contentsOfFile: pidFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines))!
        XCTAssertEqual(kill(pid, 0), 0)
        child.closeParentEnd() // what the kernel does when the app crashes
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(kill(pid, 0), -1)
    }

    func testExitStatusIsPassedThrough() {
        let child = ParentBoundProcess(executable: "/bin/sh", arguments: ["-c", "exit 7"])
        try! child.run()
        XCTAssertEqual(child.waitForExit(), 7)
    }

    func testArgumentsWithSpacesArePreserved() {
        let out = dir.appendingPathComponent("a file").path
        let child = ParentBoundProcess(executable: "/usr/bin/touch", arguments: [out])
        try! child.run()
        XCTAssertEqual(child.waitForExit(), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: out))
    }
}
