import AppKit

Theme.adoptAccent()

#if DEBUG
// Developer entry points. None of this exists in release builds.
let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "--snapshot": exit(Snapshot.run(Array(arguments.dropFirst())))
case "--selftest": exit(SelfTest.run())
case "--replay": exit(TouchRecorder.replay(Array(arguments.dropFirst())))
case "--listen": exit(TouchRecorder.listen(Array(arguments.dropFirst())))
case "--motion": exit(MotionProbe.run(Array(arguments.dropFirst())))
case "--players": exit(PlayerProbe.list())
case "--nudge": exit(PlayerProbe.nudge(Array(arguments.dropFirst())))
case "--focus": exit(PlayerProbe.focus(Array(arguments.dropFirst())))
case "--seekbar": exit(PlayerProbe.seekBar(Array(arguments.dropFirst())))
case "--glossary":
    print(Glossary.markdown)
    exit(0)
default: break
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
