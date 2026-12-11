import AppKit

let args = CommandLine.arguments
if args.count >= 3, args[1] == "--selftest" {
    exit(SelfTest.run(outDir: args[2]))
}
if args.count >= 3, args[1] == "--selftest-update" {
    Task { @MainActor in exit(await UpdateSelfTest.online(dir: args[2])) }
    RunLoop.main.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
