import Cocoa

let supportDir = NSHomeDirectory() + "/Library/Application Support/LiveWallpaper"
try? FileManager.default.createDirectory(atPath: supportDir, withIntermediateDirectories: true)
let lockOutcome = SingleInstanceLock.acquire(path: supportDir + "/instance.lock")
switch lockOutcome {
case .acquired:
    break
case .heldByAnother:
    NSLog("LiveWallpaper is already running; exiting")
    exit(0)
case .unavailable(let code):
    NSLog("Instance lock unavailable (errno \(code)); continuing without it")
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
// withExtendedLifetime prevents -O from releasing the delegate early.
// NSApplication.delegate is weak, so without this the optimizer can free
// the AppDelegate after assignment, leaving autoreleased objects dangling.
// lockOutcome owns the lock: releasing it would let a second copy start.
withExtendedLifetime((delegate, lockOutcome)) {
    app.run()
}
