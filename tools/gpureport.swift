// gpureport.swift — sample GPU/display IOReport channels (what powermetrics/Activity Monitor read)
// without sudo. Shows whether WhateverXe/AGPM publish live values.
// usage: swift tools/gpureport.swift [seconds=5] [group ...]
//        default groups: "GPU C-States" "Display" "AGPMStatistics" "GPU Stats" "GPU Performance States"
import Foundation

typealias CFD = CFDictionary
let lib = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW)!
func sym<T>(_ n: String, _ t: T.Type) -> T { unsafeBitCast(dlsym(lib, n)!, to: t) }

let copyGroup = sym("IOReportCopyChannelsInGroup",
    (@convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?).self)
let merge = sym("IOReportMergeChannels",
    (@convention(c) (CFMutableDictionary, CFMutableDictionary, CFTypeRef?) -> Void).self)
let subscribe = sym("IOReportCreateSubscription",
    (@convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> OpaquePointer?).self)
let samples = sym("IOReportCreateSamples",
    (@convention(c) (OpaquePointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?).self)
let delta = sym("IOReportCreateSamplesDelta",
    (@convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?).self)
let iterate = sym("IOReportIterate",
    (@convention(c) (CFDictionary, @convention(block) (CFDictionary) -> Int32) -> Void).self)
let getGroup = sym("IOReportChannelGetGroup", (@convention(c) (CFDictionary) -> Unmanaged<CFString>?).self)
let getSub = sym("IOReportChannelGetSubGroup", (@convention(c) (CFDictionary) -> Unmanaged<CFString>?).self)
let getName = sym("IOReportChannelGetChannelName", (@convention(c) (CFDictionary) -> Unmanaged<CFString>?).self)
let getDriver = sym("IOReportChannelGetDriverName", (@convention(c) (CFDictionary) -> Unmanaged<CFString>?).self)
let getFormat = sym("IOReportChannelGetFormat", (@convention(c) (CFDictionary) -> Int32).self)
let simpleValue = sym("IOReportSimpleGetIntegerValue", (@convention(c) (CFDictionary, Int32) -> Int64).self)
let stateCount = sym("IOReportStateGetCount", (@convention(c) (CFDictionary) -> Int32).self)
let stateName = sym("IOReportStateGetNameForIndex", (@convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?).self)
let stateRes = sym("IOReportStateGetResidency", (@convention(c) (CFDictionary, Int32) -> Int64).self)

var args = Array(CommandLine.arguments.dropFirst())
let secs = Double(args.first ?? "") ?? 5; if Double(args.first ?? "") != nil { args.removeFirst() }
let groups = args.isEmpty ? ["GPU C-States", "Display", "AGPMStatistics", "GPU Stats", "GPU Performance States"] : args

var all: CFMutableDictionary? = nil
for g in groups {
    guard let ch = copyGroup(g as CFString, nil, 0, 0, 0)?.takeRetainedValue() else { continue }
    let n = (ch as NSDictionary)["IOReportChannels"] as? [Any] ?? []
    print("group \(g): \(n.count) channel(s)")
    if n.isEmpty { continue }
    if let a = all { merge(a, ch, nil) } else { all = ch }
}
guard let chans = all else { print("no channels found"); exit(1) }
var subbed: Unmanaged<CFMutableDictionary>? = nil
guard let sub = subscribe(nil, chans, &subbed, 0, nil), let s = subbed?.takeRetainedValue() else {
    print("subscription failed"); exit(1)
}
let a = samples(sub, s, nil)!.takeRetainedValue()
Thread.sleep(forTimeInterval: secs)
let b = samples(sub, s, nil)!.takeRetainedValue()
let d = delta(a, b, nil)!.takeRetainedValue()
print(String(format: "--- deltas over %.1f s ---", secs))
iterate(d) { c in
    let g = getGroup(c)?.takeUnretainedValue() as String? ?? "?"
    let sg = getSub(c)?.takeUnretainedValue() as String? ?? ""
    let n = getName(c)?.takeUnretainedValue() as String? ?? "?"
    let drv = (getDriver(c)?.takeUnretainedValue() as String? ?? "?").split(separator: " ").first.map(String.init) ?? "?"
    let head = "\(g)\(sg.isEmpty ? "" : "/" + sg) [\(drv)] \(n)"
    switch getFormat(c) {
    case 1: print("\(head) = \(simpleValue(c, 0))")                       // simple counter
    case 2:                                                                 // state residencies
        let k = stateCount(c); var parts: [String] = []; var tot: Int64 = 0
        for i in 0..<k { tot += stateRes(c, i) }
        for i in 0..<k {
            let r = stateRes(c, i); let nm = stateName(c, i)?.takeUnretainedValue() as String? ?? "\(i)"
            if r != 0 { parts.append(String(format: "%@ %.1f%%", nm, tot > 0 ? 100 * Double(r) / Double(tot) : 0)) }
        }
        print("\(head) states=\(k) total=\(tot): \(parts.isEmpty ? "all zero" : parts.joined(separator: ", "))")
    default: print("\(head) format=\(getFormat(c)) (not decoded)")
    }
    return 0
}
