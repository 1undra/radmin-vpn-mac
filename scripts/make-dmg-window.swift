// SPDX-License-Identifier: GPL-3.0-only
// Lays out the window of a mounted, writable installer image: background, icon places and
// volume icon. The Finder reads all of it from .DS_Store, written here directly so that a
// build neither opens windows nor needs permission to control the Finder.
import AppKit
import Foundation

let volume = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

let window = CGSize(width: 600, height: 360), titleBar: CGFloat = 32
let iconSize: CGFloat = 128
let places: [(name: String, center: CGPoint)] = [("Applications", CGPoint(x: 435, y: 164)), ("RadminVPN.app", CGPoint(x: 165, y: 164))]

// MARK: Background

func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
}
/// Larger than the window, so that enlarging it does not uncover another color.
let canvas = CGSize(width: 1200, height: 800)
/// Plain and light: with a picture behind them, the Finder writes the names in black even in the dark appearance.
func drawBackground() {
    let shades = NSGradient(colors: [color(0xF7FAFC), color(0xD9E6EF)])!
    shades.draw(from: .zero, to: NSPoint(x: 0, y: window.height), options: .drawsAfterEndingLocation)
    let arrow = NSBezierPath(), middle = CGPoint(x: window.width / 2, y: places[0].center.y)
    arrow.move(to: NSPoint(x: middle.x - 22, y: middle.y)); arrow.line(to: NSPoint(x: middle.x + 22, y: middle.y))
    arrow.move(to: NSPoint(x: middle.x + 13, y: middle.y - 9)); arrow.line(to: NSPoint(x: middle.x + 22, y: middle.y)); arrow.line(to: NSPoint(x: middle.x + 13, y: middle.y + 9))
    arrow.lineWidth = 2.5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    color(0x7E9BAF).setStroke(); arrow.stroke()
}
let picture = NSImage(size: canvas)
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width) * scale, pixelsHigh: Int(canvas.height) * scale, bitsPerSample: 8, samplesPerPixel: 3,
                                  hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!.retagging(with: .sRGB)!
    bitmap.size = canvas
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    context.cgContext.translateBy(x: 0, y: canvas.height); context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    drawBackground()
    NSGraphicsContext.restoreGraphicsState()
    picture.addRepresentation(bitmap)
}
let folder = volume.appendingPathComponent(".background", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let background = folder.appendingPathComponent("background.tiff")
try picture.tiffRepresentation(using: .lzw, factor: 0)!.write(to: background)

// MARK: .DS_Store

extension Data {
    mutating func add(_ value: UInt32) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func add(_ value: Int) { add(UInt32(value)) }
    mutating func pad(to size: Int) { precondition(count <= size); append(Data(count: size - count)) }
}
func record(_ file: String, _ key: String, _ type: String, _ value: Data) -> Data {
    var data = Data()
    data.add(file.utf16.count)
    for unit in file.utf16 { data.append(UInt8(unit >> 8)); data.append(UInt8(unit & 0xFF)) }
    data.append(Data(key.utf8)); data.append(Data(type.utf8))
    if type == "blob" { data.add(value.count) }
    return data + value
}
func plist(_ value: [String: Any]) throws -> Data { try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0) }
func number(_ value: Int) -> Data { var data = Data(); data.add(value); return data }

func short(_ value: Int) -> Data { Data([UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]) }
/// Alias record, version 2, to a file one folder below the volume's root. Written by hand so
/// that it names the volume as people will mount it, wherever this build mounted it, and
/// without the bookmark the Finder adds, which holds the name of the user who built it.
func aliasRecord(to file: URL) throws -> Data {
    let name = "RadminVPN", folder = file.deletingLastPathComponent()
    func seconds(_ url: URL) throws -> UInt32 {
        UInt32((try FileManager.default.attributesOfItem(atPath: url.path)[.creationDate] as! Date).timeIntervalSince1970 + 2_082_844_800)
    }
    func identifier(_ url: URL) throws -> Int { (try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as! NSNumber).intValue }
    func pascal(_ text: String, _ size: Int) -> Data { var data = Data([UInt8(text.utf8.count)] + Array(text.utf8)); data.pad(to: size); return data }
    func unicode(_ text: String) -> Data { text.utf16.reduce(short(text.utf16.count)) { $0 + short(Int($1)) } }
    var body = short(2) + short(0) + pascal(name, 28)
    body.add(try seconds(volume)); body.append(Data("H+".utf8)); body.append(short(5))
    body.add(try identifier(folder)); body.append(pascal(file.lastPathComponent, 64))
    body.add(try identifier(file)); body.add(try seconds(file)); body.append(Data(count: 8))
    body.append(short(-1) + short(-1)); body.add(0); body.append(Data(count: 12))
    let details: [(Int, Data)] = [
        (0, Data(folder.lastPathComponent.utf8)), (1, number(try identifier(folder))),
        (2, Data("\(name):\(folder.lastPathComponent):\(file.lastPathComponent)".utf8)),
        (14, unicode(file.lastPathComponent)), (15, unicode(name)),
        (18, Data("/\(folder.lastPathComponent)/\(file.lastPathComponent)".utf8)), (19, Data("/Volumes/\(name)".utf8)),
    ]
    for (tag, value) in details { body.append(short(tag) + short(value.count) + value + Data(count: value.count % 2)) }
    body.append(short(-1) + short(0))
    return Data(count: 4) + short(body.count + 6) + body
}
let view: [String: Any] = [
    "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": Double(iconSize), "textSize": 13.0, "labelOnBottom": true,
    "showIconPreview": true, "showItemInfo": false, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
    "backgroundType": 2, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0, "backgroundImageAlias": try aliasRecord(to: background),
]
let frame: [String: Any] = [
    "WindowBounds": "{{240, 240}, {\(Int(window.width)), \(Int(window.height + titleBar))}}", "ShowStatusBar": false, "ShowPathbar": false,
    "ShowTabView": false, "ShowToolbar": false, "ShowSidebar": false, "ContainerShowSidebar": false, "SidebarWidth": 0,
]
// Records are sorted by file name, then by key.
var records = [
    record(".", "bwsp", "blob", try plist(frame)),
    record(".", "icvp", "blob", try plist(view)),
    record(".", "vSrn", "long", number(1)),
]
for place in places {
    var spot = Data(); spot.add(Int(place.center.x)); spot.add(Int(place.center.y)); spot.add(0xFFFF_FFFF as UInt32); spot.add(0xFFFF_0000 as UInt32)
    records.append(record(place.name, "Iloc", "blob", spot))
}
// A "buddy allocator" file: block 0 is the directory, block 1 the tree header, block 2 its only leaf.
// Offsets are counted from the fifth byte; the low five bits of an address give the block size.
var leaf = Data(); leaf.add(0); leaf.add(records.count); records.forEach { leaf.append($0) }
let leafBits = max(12, Int(ceil(log2(Double(leaf.count))))), leafOffset = 1 << leafBits
var tree = Data(); for value in [2, 0, records.count, 1, 0x1000] { tree.add(value) }
let addresses = [0x800 | 11, 0x20 | 5, leafOffset | leafBits]
var directory = Data(); directory.add(addresses.count); directory.add(0)
for index in 0..<256 { directory.add(index < addresses.count ? addresses[index] : 0) }
directory.add(1); directory.append(4); directory.append(Data("DSDB".utf8)); directory.add(1)
/// What the three blocks and the header leave unused, by block size.
var free = [[Int]](repeating: [], count: 32)
free[6] = [0x40]; free[7] = [0x80]; free[8] = [0x100]; free[9] = [0x200]; free[10] = [0x400]
for bits in 12..<31 where bits != leafBits { free[bits] = [1 << bits] }
for offsets in free { directory.add(offsets.count); offsets.forEach { directory.add($0) } }
directory.pad(to: 0x800)

var store = Data(); store.add(1); store.append(Data("Bud1".utf8))
store.add(0x800); store.add(0x800); store.add(0x800)
store.append(contentsOf: [0, 0, 0x10, 0x0C, 0, 0, 0, 0x87, 0, 0, 0x20, 0x0B, 0, 0, 0, 0])
store.pad(to: 4 + 0x20); store.append(tree); store.pad(to: 4 + 0x800)
store.append(directory); store.pad(to: 4 + leafOffset)
store.append(leaf); store.pad(to: 4 + leafOffset * 2)
try store.write(to: volume.appendingPathComponent(".DS_Store"))

// MARK: Volume icon

let icon = volume.appendingPathComponent("RadminVPN.app/Contents/Resources/AppIcon.icns")
guard let image = NSImage(contentsOf: icon), NSWorkspace.shared.setIcon(image, forFile: volume.path) else { fatalError("Cannot set the volume icon") }
