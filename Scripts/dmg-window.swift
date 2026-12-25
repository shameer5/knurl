// Gives the disk image's window its look: its size, the picture behind it, and where the two icons sit.
//
//   swift Scripts/dmg-window.swift write <volume root>    the image mounted for writing, with everything on it
//   swift Scripts/dmg-window.swift check <volume root>    the finished image mounted: reads the look back
//
// Scripts/make-dmg.sh runs both. Needs only the Command Line Tools.
//
// Finder keeps a folder's view in the .DS_Store inside it: a small allocator ("Bud1") holding one B-tree
// leaf of records. Finder is not asked to write it, because that means opening the window on the screen of
// whoever packs the image. The records are the ones a working image carries on macOS 26.5. The picture is
// named by an alias record, built from what the mounted volume says about itself, so the look can only be
// written once the volume exists.

import Foundation

// The look. Scripts/make-dmg-background.swift draws the picture for these places.
let content = (width: 640, height: 400)                     // points: what the window shows of the picture
let titleBar = 28                                           // the window's frame is the picture plus this
let iconSize = 144.0, textSize = 12.0
let picture = ".background.tiff"
/// The middle of each icon, counted from the top left of the picture.
let places: [(name: String, x: UInt32, y: UInt32)] = [("Knurl.app", 170, 244), ("Applications", 516, 130)]

func be16(_ v: UInt16) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
func be32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
func be64(_ v: UInt64) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
func utf16(_ s: String) -> Data { s.utf16.reduce(into: Data()) { $0 += be16($1) } }
func ascii(_ s: String) -> Data { s.data(using: .ascii)! }
func fail(_ why: String) -> Never { FileHandle.standardError.write(Data(("dmg-window: " + why + "\n").utf8)); exit(1) }

/// One record as stored: the value is everything after the four-letter type.
struct Record { let name: String; let id: String; let type: String; let value: Data }

func blob(_ d: Data) -> Data { be32(UInt32(d.count)) + d }
func plist(_ d: [String: Any]) -> Data { try! PropertyListSerialization.data(fromPropertyList: d, format: .binary, options: 0) }

// A block's address is its offset with log2 of its size in the low five bits. Offsets count from byte 4.
let bookAt = 0x800, treeAt = 0x20, leafAt = 0x2000

/// The whole file: a header, a 32-byte block naming the tree's root, the allocator's own block, one leaf.
func store(_ records: [Record]) -> Data {
    // Finder looks records up by name without regard to case, then by id, so they are kept in that order.
    let sorted = records.sorted { a, b in
        let x = a.name.lowercased(), y = b.name.lowercased()
        return x == y ? a.id < b.id : x < y
    }
    var leaf = be32(0) + be32(UInt32(sorted.count))
    for r in sorted { leaf += be32(UInt32(r.name.utf16.count)) + utf16(r.name) + ascii(r.id) + ascii(r.type) + r.value }
    guard leaf.count <= 8192 else { fail("the records do not fit one leaf") }

    var book = be32(3) + be32(0)
    let addresses = [UInt32(bookAt | 11), UInt32(treeAt | 5), UInt32(leafAt | 13)]
    for i in 0..<256 { book += be32(i < addresses.count ? addresses[i] : 0) }
    book += be32(1) + Data([4]) + ascii("DSDB") + be32(1)
    // What is left free, one list per power of two: 64 to 1024, 4096, and 16384 upward.
    let free = Set(6...10).union([12]).union(14...30)
    for n in 0..<32 { book += free.contains(n) ? be32(1) + be32(UInt32(1) << UInt32(n)) : be32(0) }

    var file = Data(count: 4 + 0x4000)
    func put(_ d: Data, at offset: Int) { file.replaceSubrange(4 + offset ..< 4 + offset + d.count, with: d) }
    file.replaceSubrange(0..<4, with: be32(1))
    put(ascii("Bud1") + be32(UInt32(bookAt)) + be32(0x800) + be32(UInt32(bookAt))
        + Data([0, 0, 0x10, 0x0c, 0, 0, 0, 0x87, 0, 0, 0x20, 0x0b, 0, 0, 0, 0]), at: 0)
    put(be32(2) + be32(0) + be32(UInt32(sorted.count)) + be32(1) + be32(0x1000), at: treeAt)
    put(book, at: bookAt)
    put(leaf, at: leafAt)
    return file
}

/// The records in a file `store` wrote. Nothing else is read: one leaf, and the three kinds of value used here.
func stored(in file: Data) -> [Record] {
    guard file.count == 4 + 0x4000, file.subdata(in: 4..<8) == ascii("Bud1") else { fail("the .DS_Store is not one this script wrote") }
    var at = 4 + leafAt
    func take(_ n: Int) -> Data {
        guard n >= 0, at + n <= file.count else { fail("the .DS_Store is cut short") }
        defer { at += n }
        return file.subdata(in: at..<at + n)
    }
    func number() -> Int { take(4).reduce(0) { $0 << 8 | Int($1) } }
    guard number() == 0 else { fail("the .DS_Store has more than one leaf") }
    return (0..<number()).map { _ in
        let letters = [UInt8](take(2 * number()))
        let name = String(decoding: stride(from: 0, to: letters.count, by: 2).map { UInt16(letters[$0]) << 8 | UInt16(letters[$0 + 1]) }, as: UTF16.self)
        let id = String(decoding: take(4), as: UTF8.self), type = String(decoding: take(4), as: UTF8.self)
        switch type {
        case "blob": return Record(name: name, id: id, type: type, value: blob(take(number())))
        case "type", "long": return Record(name: name, id: id, type: type, value: take(4))
        default: fail("the .DS_Store holds a \(type) record, which this script does not write")
        }
    }
}

/// The property list in a blob, if that is what it holds.
func list(_ value: Data) -> NSDictionary? {
    (try? PropertyListSerialization.propertyList(from: Data(value.dropFirst(4)), format: nil)) as? NSDictionary
}

/// A property list's keys come out in another order from run to run, so two of them are the same when they
/// say the same. Any other value has to be the same bytes.
func same(_ a: Data, _ b: Data) -> Bool {
    if a == b { return true }
    guard let x = list(a), let y = list(b) else { return false }
    return x == y
}

/// Seconds since 1904, which is how an alias counts time.
func mac(_ date: Date) -> UInt32 { UInt32(date.timeIntervalSince1970 + 2_082_844_800) }

/// A version 2 alias record for a file at the root of a mounted volume: how the view names its picture.
func alias(onVolumeAt root: URL, file: String) -> Data {
    let item = root.appendingPathComponent(file)
    guard let said = try? root.resourceValues(forKeys: [.volumeCreationDateKey, .volumeNameKey]),
          let volumeMade = said.volumeCreationDate, let volume = said.volumeName,
          let fileMade = try? item.resourceValues(forKeys: [.creationDateKey]).creationDate else { fail("cannot read the volume or \(file) on it") }
    var rootStat = stat(), fileStat = stat()
    guard stat(root.path, &rootStat) == 0, stat(item.path, &fileStat) == 0 else { fail("cannot read the volume or \(file) on it") }

    func pascal(_ s: String, _ width: Int) -> Data {
        let b = Array(s.utf8.prefix(width - 1))
        return Data([UInt8(b.count)] + b + [UInt8](repeating: 0, count: width - 1 - b.count))
    }
    var d = Data(count: 4) + be16(0) + be16(2) + be16(0)
    d += pascal(volume, 28) + be32(mac(volumeMade)) + ascii("H+") + be16(0) + be32(UInt32(rootStat.st_ino))
    d += pascal(file, 64) + be32(UInt32(fileStat.st_ino)) + be32(mac(fileMade)) + Data(count: 8) + be16(0xFFFF) + be16(0xFFFF) + be32(0) + Data(count: 12)
    precondition(d.count == 150)
    func tag(_ t: UInt16, _ v: Data) { d += be16(t) + be16(UInt16(v.count)) + v; if v.count % 2 == 1 { d.append(0) } }
    func wide(_ s: String) -> Data { be16(UInt16(s.utf16.count)) + utf16(s) }
    tag(0, Data(volume.utf8))                                   // the folder it is in: the volume itself
    tag(16, be64(UInt64(mac(volumeMade)) << 16)); tag(17, be64(UInt64(mac(fileMade)) << 16))
    tag(2, Data("\(volume):\(file)".utf8)); tag(14, wide(file)); tag(15, wide(volume))
    // Where the volume is found once somebody opens the image.
    tag(18, Data("/\(file)".utf8)); tag(19, Data("/Volumes/\(volume)".utf8))
    tag(0xFFFF, Data())
    d.replaceSubrange(4..<6, with: be16(UInt16(d.count)))
    return d
}

/// The look as records, for one mounted volume: the picture is named by what that volume says of itself.
func look(on root: URL) -> [Record] {
    [
        // The window, with every bar off.
        Record(name: ".", id: "bwsp", type: "blob", value: blob(plist([
            "WindowBounds": "{{200, 120}, {\(content.width), \(content.height + titleBar)}}",
            "ShowToolbar": false, "ShowSidebar": false, "ContainerShowSidebar": false, "ShowStatusBar": false,
            "ShowPathbar": false, "ShowTabView": false, "PreviewPaneVisibility": false, "SidebarWidth": 180,
        ]))),
        Record(name: ".", id: "icvl", type: "type", value: ascii("icnv")),
        // The icon view: a picture for a background, and icons where they were put, not on a grid. Finder
        // drops a view with keys missing, so every key it writes itself is here.
        Record(name: ".", id: "icvp", type: "blob", value: blob(plist([
            "viewOptionsVersion": 1, "backgroundType": 2, "backgroundImageAlias": alias(onVolumeAt: root, file: picture),
            "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
            "iconSize": iconSize, "textSize": textSize, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
            "scrollPositionX": 0.0, "scrollPositionY": 0.0, "arrangeBy": "none",
            "labelOnBottom": true, "showIconPreview": false, "showItemInfo": false,
        ]))),
        Record(name: ".", id: "vSrn", type: "long", value: be32(1)),
    ] + places.map {
        Record(name: $0.name, id: "Iloc", type: "blob", value: blob(be32($0.x) + be32($0.y) + Data([0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0, 0])))
    }
}

func write(to root: URL) {
    for place in places {
        guard (try? root.appendingPathComponent(place.name).checkResourceIsReachable()) == true
                || (try? FileManager.default.destinationOfSymbolicLink(atPath: root.appendingPathComponent(place.name).path)) != nil
        else { fail("no \(place.name) on the volume") }
    }
    let all = look(on: root)
    do { try store(all).write(to: root.appendingPathComponent(".DS_Store")) } catch { fail("cannot write the .DS_Store: \(error.localizedDescription)") }
    print("dmg-window: wrote \(all.count) records")
}

/// Reads the look back from a mounted image. Record for record it has to be what `look` gives for that
/// volume: nothing missing, nothing more, nothing changed. Then the system is asked to find the picture from
/// the record, which is the one part of this that `write` has no hand in.
func check(_ root: URL) {
    guard let file = try? Data(contentsOf: root.appendingPathComponent(".DS_Store")) else { fail("no .DS_Store on the volume") }
    func label(_ record: Record) -> String { "\(record.name) \(record.id)" }
    let found = stored(in: file), wanted = look(on: root)
    guard found.map(label).sorted() == wanted.map(label).sorted() else {
        fail("the .DS_Store holds \(found.map(label).sorted()), not \(wanted.map(label).sorted())")
    }
    for record in wanted {
        let other = found.first { label($0) == label(record) }!
        guard other.type == record.type, same(other.value, record.value) else { fail("\(label(record)) is not what this script writes for this volume") }
    }
    // Deprecated with the rest of the Carbon Alias Manager, and still the system's one way to read an alias
    // record, which is what the view holds. make-dmg.sh runs this with warnings off.
    guard let record = list(found.first { label($0) == ". icvp" }!.value)?["backgroundImageAlias"] as? Data,
          let bookmark = CFURLCreateBookmarkDataFromAliasRecord(nil, record as CFData)?.takeRetainedValue() else { fail("the view names no picture the system can read") }
    var stale = false
    guard let resolved = try? URL(resolvingBookmarkData: bookmark as Data, options: [.withoutUI, .withoutMounting],
                                  relativeTo: nil, bookmarkDataIsStale: &stale) else { fail("the system cannot find the picture the view names") }
    let here = root.appendingPathComponent(picture).resolvingSymlinksInPath().path
    var finds = "the system finds the picture"
    if resolved.resolvingSymlinksInPath().path != here {
        // An alias knows its volume by name. While another volume of that name is mounted, an earlier image of
        // this app for one, the system is led to the picture on that one, whichever of the two is asked about.
        guard let name = try? root.resourceValues(forKeys: [.volumeNameKey]).volumeName, resolved.lastPathComponent == picture,
              (try? resolved.resourceValues(forKeys: [.volumeNameKey]).volumeName) == name else { fail("the view's picture is \(resolved.path), not \(here)") }
        finds = "the system is led to the picture on another mounted volume named \(name), at \(resolved.deletingLastPathComponent().path)"
    }
    print("dmg-window: \(content.width) by \(content.height), \(places.map { "\($0.name) at \($0.x), \($0.y)" }.joined(separator: ", ")), and \(finds)")
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 2 else { fail("usage: swift Scripts/dmg-window.swift write|check <volume root>") }
let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
switch arguments[0] {
case "write": write(to: root)
case "check": check(root)
default: fail("usage: swift Scripts/dmg-window.swift write|check <volume root>")
}
