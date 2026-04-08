import AppKit

let app = NSApplication.shared
let delegate = SlappyAppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
