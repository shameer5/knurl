import Foundation

/// The DDC/CI messages a brightness control needs, as the bytes that travel down the display cable.
/// A monitor that is not Apple's is asked and told its brightness this way.
public enum DDCMessage {
    /// The monitor's brightness control ("luminance", VCP code 0x10).
    public static let brightness: UInt8 = 0x10

    // A message is checked by XOR-ing every byte with the addresses it travels between.
    private static let monitor: UInt8 = 0x6E, host: UInt8 = 0x51, hostAsSeenByMonitor: UInt8 = 0x50

    /// "Set this control to this value."
    public static func set(_ control: UInt8, to value: UInt16) -> [UInt8] {
        let body: [UInt8] = [0x84, 0x03, control, UInt8(value >> 8), UInt8(value & 0xFF)]
        return body + [body.reduce(monitor ^ host, ^)]
    }

    /// "Where is this control?" The check byte leaves the host address out: that is the form
    /// MonitorControl sends through the same system call, and the one monitors are known to answer.
    public static func ask(_ control: UInt8) -> [UInt8] {
        let body: [UInt8] = [0x82, 0x01, control]
        return body + [body.reduce(monitor, ^)]
    }

    /// How many bytes to read back after `ask`.
    public static let answerLength = 11

    /// The monitor's answer to `ask`: where the control is and how far it goes.
    /// nil when the bytes do not add up, are about another control, or give no range.
    public static func answer(_ bytes: [UInt8], for control: UInt8) -> (current: UInt16, max: UInt16)? {
        guard bytes.count >= answerLength,
              bytes[0..<10].reduce(hostAsSeenByMonitor, ^) == bytes[10],
              bytes[2] == 0x02, bytes[4] == control else { return nil }
        let max = UInt16(bytes[6]) << 8 | UInt16(bytes[7]), current = UInt16(bytes[8]) << 8 | UInt16(bytes[9])
        guard max > 0 else { return nil }
        return (min(current, max), max)
    }
}
