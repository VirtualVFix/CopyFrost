// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

// Print the id and frame of the fixture host's largest window above the desktop, or fail when it is off screen or covered.

import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]), pid > 0,
      let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == "ai.copyfrost.CopyFrost.UITestHost",
      let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]]
else { exit(2) }
// The list runs front to back.
var candidates: [(Int, CGRect)] = []
for info in windows {
    guard info[kCGWindowOwnerPID as String] as? Int32 == pid, (info[kCGWindowLayer as String] as? Int ?? 0) >= 0,
          (info[kCGWindowAlpha as String] as? Double ?? 0) > 0.2,
          let id = info[kCGWindowNumber as String] as? Int,
          let bounds = info[kCGWindowBounds as String] as? [String:NSNumber],
          let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"],
          w.intValue > 185, h.intValue > 100 else { continue }
    let rect = CGRect(x: x.doubleValue, y: y.doubleValue, width: w.doubleValue, height:h.doubleValue)
    candidates.append((id, rect))
}
guard let chosen = candidates.max(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) else {exit(3)}
let d = CGDisplayBounds(CGMainDisplayID())
// A popover or sheet in front of the window can reach past its edge; the picture takes both.
var b = chosen.1
for (_, rect) in candidates.prefix(while: { $0.0 != chosen.0 }) where rect.intersects(chosen.1) {
    b = b.union(rect)
}
b = b.intersection(d.insetBy(dx: -1, dy: -1)).integral
guard d.width>0,d.height>0,d.insetBy(dx:-1,dy:-1).contains(b) else {
    print("outside",Int(b.origin.x),Int(b.origin.y),Int(b.size.width),Int(b.size.height),Int(d.width),Int(d.height))
    exit(4)
}
// A question of macOS above the window would get into the picture. The Dock and the menu bar are on layer 20 and higher.
for info in windows {
    if info[kCGWindowNumber as String] as? Int == chosen.0 { break }
    guard info[kCGWindowOwnerPID as String] as? Int32 != pid, (info[kCGWindowLayer as String] as? Int ?? 0) < 20,
          (info[kCGWindowAlpha as String] as? Double ?? 0) > 0.2,
          let bounds = info[kCGWindowBounds as String] as? NSDictionary,
          let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), rect.intersects(b) else { continue }
    print("covered by", info[kCGWindowOwnerName as String] as? String ?? "another app")
    exit(5)
}
print(chosen.0,Int(b.minX),Int(b.minY),Int(b.width),Int(b.height),Int(d.width),Int(d.height))
