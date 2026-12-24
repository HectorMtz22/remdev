import Cocoa

let supportDir = NSHomeDirectory() + "/Library/Application Support/LiveWallpaper"
try? FileManager.default.createDirectory(atPath: supportDir, withIntermediateDirectories: true)
guard let instanceLock = SingleInstanceLock(path: supportDir + "/instance.lock") else {
    NSLog("LiveWallpaper is already running; exiting")
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
// withExtendedLifetime prevents -O from releasing the delegate early.
// NSApplication.delegate is weak, so without this the optimizer can free
// the AppDelegate after assignment, leaving autoreleased objects dangling.
withExtendedLifetime((delegate, instanceLock)) {
    app.run()
}
