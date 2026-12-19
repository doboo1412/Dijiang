import Foundation
import CoreGraphics
let pid = Int(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
for row in list where row["kCGWindowOwnerPID"] as? Int == pid {
    print(row["kCGWindowLayer"] ?? "", row["kCGWindowBounds"] ?? "")
}
