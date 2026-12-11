import AppKit

let args = CommandLine.arguments
if args.count >= 3, args[1] == "--selftest" {
    exit(SelfTest.run(outDir: args[2]))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
