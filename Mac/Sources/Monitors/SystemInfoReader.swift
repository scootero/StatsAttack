// =============================================================================
// SystemInfoReader.swift — Mac model, chip, macOS version, uptime, thermals.
// =============================================================================

import Foundation
import IOKit

final class SystemInfoReader {
    private lazy var modelName = Self.friendlyModelName()
    private lazy var chipName = CPUMonitor.sysctlString("machdep.cpu.brand_string") ?? ""
    private lazy var osVersion: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }()

    func read() -> SystemInfo {
        SystemInfo(
            modelName: modelName,
            chipName: chipName,
            osVersion: osVersion,
            uptime: ProcessInfo.processInfo.systemUptime,
            thermalState: Self.thermalLabel(ProcessInfo.processInfo.thermalState)
        )
    }

    static func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    /// "MacBook Air" from an identifier like "Mac15,12" is not available offline,
    /// so map the family prefix; good enough for a header line.
    private static func friendlyModelName() -> String {
        if let marketing = appleSiliconProductName() { return marketing }
        let id = CPUMonitor.sysctlString("hw.model") ?? "Mac"
        if id.hasPrefix("MacBookAir") { return "MacBook Air" }
        if id.hasPrefix("MacBookPro") { return "MacBook Pro" }
        if id.hasPrefix("Macmini") { return "Mac mini" }
        if id.hasPrefix("iMac") { return "iMac" }
        if id.hasPrefix("MacPro") { return "Mac Pro" }
        // Apple silicon models report "Mac14,2"-style ids: show the id as-is.
        return id
    }

    /// Apple silicon Macs publish their marketing name in the device tree,
    /// e.g. "MacBook Air (13-inch, M4, 2025)". nil on Intel Macs.
    private static func appleSiliconProductName() -> String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        guard let value = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString,
                                                          kCFAllocatorDefault, 0)?.takeRetainedValue(),
              let data = value as? Data else { return nil }
        let name = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0").union(.whitespaces))
        return name.isEmpty ? nil : name
    }
}
