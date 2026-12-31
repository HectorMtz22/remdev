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

    private func acquire(_ path: String) -> SingleInstanceLock? {
        if case .acquired(let lock) = SingleInstanceLock.acquire(path: path) { return lock }
        return nil
    }

    func testSecondInstanceIsToldLockIsHeld() {
        let path = dir.appendingPathComponent("lock").path
        let first = acquire(path)
        XCTAssertNotNil(first)
        guard case .heldByAnother = SingleInstanceLock.acquire(path: path) else {
            return XCTAssertTrue(false, "expected heldByAnother")
        }
        withExtendedLifetime(first) {}
    }

    func testLockIsAvailableAgainAfterHolderGoesAway() {
        let path = dir.appendingPathComponent("lock").path
        var first = acquire(path)
        XCTAssertNotNil(first)
        first = nil
        XCTAssertNotNil(acquire(path))
    }

    /// Must be distinguishable from "held", or the app could never start.
    func testUnopenableLockFileIsNotReportedAsHeld() {
        let path = dir.appendingPathComponent("missing/lock").path
        guard case .unavailable(let code) = SingleInstanceLock.acquire(path: path) else {
            return XCTAssertTrue(false, "expected unavailable")
        }
        XCTAssertEqual(code, ENOENT)
    }

    // MARK: - AerialSync

    @discardableResult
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

    func testInstallReplacesTargetAndFailedInstallKeepsIt() {
        let source = write("new", "source.mov")
        let target = write("old", "target.mov")
        try! AerialSync.install(source: source, target: target)
        XCTAssertEqual(try String(contentsOfFile: target, encoding: .utf8), "new")
        var threw = false
        do { try AerialSync.install(source: dir.path + "/missing.mov", target: target) } catch { threw = true }
        XCTAssertTrue(threw)
        XCTAssertEqual(try String(contentsOfFile: target, encoding: .utf8), "new")
    }

    // MARK: - SaverInstaller

    private func makeSaver(_ name: String, version: String) -> String {
        let contents = dir.appendingPathComponent(name + "/Contents")
        try! FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try! PropertyListSerialization.data(
            fromPropertyList: ["CFBundleVersion": version], format: .xml, options: 0)
        try! plist.write(to: contents.appendingPathComponent("Info.plist"))
        return dir.appendingPathComponent(name).path
    }

    func testSaverIsInstalledWhenMissingOrOlder() {
        let bundled = makeSaver("bundled.saver", version: "10")
        XCTAssertTrue(SaverInstaller.needsInstall(bundled: bundled, installed: dir.path + "/none.saver"))
        XCTAssertTrue(SaverInstaller.needsInstall(bundled: bundled, installed: makeSaver("a.saver", version: "9.0")))
        XCTAssertFalse(SaverInstaller.needsInstall(bundled: bundled, installed: makeSaver("b.saver", version: "10")))
        XCTAssertFalse(SaverInstaller.needsInstall(bundled: bundled, installed: makeSaver("c.saver", version: "11")))
    }

    func testInstallingSaverReplacesTheOldBundle() {
        let bundled = makeSaver("bundled.saver", version: "2")
        let installed = makeSaver("installed.saver", version: "1.0")
        try! SaverInstaller.install(bundled: bundled, to: installed)
        let plist = "/Contents/Info.plist"
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: installed + plist)),
                       try Data(contentsOf: URL(fileURLWithPath: bundled + plist)))
    }

    private func stagingLeftovers() -> [String] {
        try! FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.contains(".livewallpaper-") }
    }

    /// Deleting the old bundle must not be a step any upgrade depends on:
    /// neither this one, nor the next one that finds it left behind.
    func testSaverUpgradesSurviveUndeletableOldBundle() {
        let installed = makeSaver("installed.saver", version: "1.0")
        let fm = FileManager.default
        try! fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: installed + "/Contents")
        defer {
            for name in stagingLeftovers() + ["installed.saver"] {
                try? fm.setAttributes([.posixPermissions: 0o755],
                                      ofItemAtPath: dir.path + "/\(name)/Contents")
            }
        }
        for version in ["2", "3"] {
            let bundled = makeSaver("bundled-\(version).saver", version: version)
            try? SaverInstaller.install(bundled: bundled, to: installed)
            XCTAssertFalse(SaverInstaller.needsInstall(bundled: bundled, installed: installed))
        }
    }

    func testSaverInstallRemovesStagingIncludingFromInterruptedRuns() {
        let bundled = makeSaver("bundled.saver", version: "2")
        let destination = dir.path + "/fresh.saver"
        _ = makeSaver("fresh.saver.livewallpaper-interrupted", version: "1")
        try! SaverInstaller.install(bundled: bundled, to: destination)
        XCTAssertFalse(SaverInstaller.needsInstall(bundled: bundled, installed: destination))
        XCTAssertEqual(stagingLeftovers(), [])
    }

    /// A saver codesign accepts, playing a video with the given content.
    private func makePlayableSaver(_ name: String, version: String, video: String? = nil) -> String {
        let saver = makeSaver(name, version: version)
        let fm = FileManager.default
        try! fm.createDirectory(atPath: saver + "/Contents/MacOS", withIntermediateDirectories: true)
        try! fm.createDirectory(atPath: saver + "/Contents/Resources", withIntermediateDirectories: true)
        try! fm.copyItem(atPath: "/usr/bin/true", toPath: saver + "/Contents/MacOS/main")
        let plist = try! PropertyListSerialization.data(fromPropertyList: [
            "CFBundleVersion": version, "CFBundleExecutable": "main",
            "CFBundleIdentifier": "test.saver", "CFBundlePackageType": "BNDL"
        ], format: .xml, options: 0)
        try! plist.write(to: URL(fileURLWithPath: saver + "/Contents/Info.plist"))
        if let video { write(video, name + "/Contents/Resources/video.mp4") }
        return saver
    }

    private func video(in saver: String, _ name: String = "video.mp4") -> String? {
        try? String(contentsOfFile: saver + "/Contents/Resources/" + name, encoding: .utf8)
    }

    private func updateFails(bundled: String?, installed: String, video: String,
                             codesign: String = "/usr/bin/codesign") -> Bool {
        do {
            try SaverInstaller.update(bundled: bundled, installed: installed,
                                      video: video, codesign: codesign)
            return false
        } catch { return true }
    }

    func testSaverUpdateWithUncopyableVideoKeepsTheWorkingSaver() {
        let bundled = makePlayableSaver("bundled.saver", version: "2")
        let installed = makePlayableSaver("installed.saver", version: "1", video: "old")
        XCTAssertTrue(updateFails(bundled: bundled, installed: installed, video: dir.path + "/gone.mp4"))
        XCTAssertEqual(video(in: installed), "old")
        // Still outdated, so the next launch tries again
        XCTAssertTrue(SaverInstaller.needsInstall(bundled: bundled, installed: installed))
        XCTAssertEqual(stagingLeftovers(), [])
    }

    func testSaverUpdateThatCannotBeSignedKeepsTheWorkingSaver() {
        let bundled = makePlayableSaver("bundled.saver", version: "2")
        let installed = makePlayableSaver("installed.saver", version: "1", video: "old")
        XCTAssertTrue(updateFails(bundled: bundled, installed: installed,
                                  video: write("new", "new.mp4"), codesign: "/usr/bin/false"))
        XCTAssertEqual(video(in: installed), "old")
        XCTAssertTrue(SaverInstaller.needsInstall(bundled: bundled, installed: installed))
    }

    func testSaverUpdateInstallsNewVersionWithNewVideoAndValidSignature() {
        let bundled = makePlayableSaver("bundled.saver", version: "2")
        let installed = makePlayableSaver("installed.saver", version: "1", video: "old")
        try! SaverInstaller.update(bundled: bundled, installed: installed, video: write("new", "new.mov"))
        XCTAssertFalse(SaverInstaller.needsInstall(bundled: bundled, installed: installed))
        XCTAssertEqual(video(in: installed, "video.mov"), "new")
        XCTAssertNil(video(in: installed))
        let verify = Process()
        verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verify.arguments = ["--verify", installed]
        try! verify.run()
        verify.waitUntilExit()
        XCTAssertEqual(verify.terminationStatus, 0)
    }

    func testChangingTheVideoDoesNotDowngradeANewerSaver() {
        let bundled = makePlayableSaver("bundled.saver", version: "2")
        let installed = makePlayableSaver("installed.saver", version: "3", video: "old")
        try! SaverInstaller.update(bundled: bundled, installed: installed, video: write("new", "new.mov"))
        XCTAssertTrue(SaverInstaller.needsInstall(bundled: installed, installed: bundled))
        XCTAssertEqual(video(in: installed, "video.mov"), "new")
        XCTAssertNil(video(in: installed))
    }

    func testSaverUpdateWithoutAnySaverReportsAnError() {
        XCTAssertTrue(updateFails(bundled: nil, installed: dir.path + "/none.saver",
                                  video: write("new", "new.mp4")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path + "/none.saver"))
    }

    // MARK: - ParentBoundProcess

    func testChildIgnoringTermIsForceKilled() {
        let pidFile = dir.appendingPathComponent("pid").path
        let child = ParentBoundProcess(
            executable: "/bin/sh",
            arguments: ["-c", "trap '' TERM; echo $$ > '\(pidFile)'; exec sleep 30"]
        )
        try! child.run()
        Thread.sleep(forTimeInterval: 0.5)
        let pid = pid_t(try! String(contentsOfFile: pidFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines))!
        child.closeParentEnd()
        Thread.sleep(forTimeInterval: 6)
        let gone = kill(pid, 0) == -1
        XCTAssertTrue(gone)
        if !gone { kill(pid, SIGKILL) }
    }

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
