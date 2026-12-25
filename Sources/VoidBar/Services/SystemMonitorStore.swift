import Foundation
import Combine

/// CPU, memory and network load, read every two seconds and only while the
/// Monitor tab is on screen.
@MainActor
final class SystemMonitorStore: ObservableObject {
    @Published var cpuUsage: Double = 0.0
    @Published var memoryUsage: Double = 0.0

    // Network speeds in bytes per second
    @Published var networkDownloadSpeed: Double = 0.0
    @Published var networkUploadSpeed: Double = 0.0

    private var timer: Timer?
    #if DEBUG
    /// Set by the demo capture, which fills in its own numbers.
    var showsDemo = false
    #endif
    /// Every `mach_host_self()` call hands out another reference to the port.
    private let host = mach_host_self()
    private var previousTicks: (total: Double, idle: Double)?
    private var previousTraffic: (bytes: [String: Traffic], at: Date)?

    struct Traffic: Equatable {
        var received: UInt32
        var sent: UInt32
    }

    func setActive(_ active: Bool) {
        #if DEBUG
        if showsDemo { return }
        #endif
        guard active != (timer != nil) else { return }
        guard active else {
            timer?.invalidate()
            timer = nil
            return
        }
        // Rates are differences between two readings; those from the last
        // visit would average everything since.
        previousTicks = nil
        previousTraffic = nil
        poll()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // The first real numbers shortly after opening, not two seconds later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.timer != nil else { return }
            self.poll()
        }
    }

    private func poll() {
        pollCPU()
        pollMemory()
        pollNetwork()
    }

    private func pollCPU() {
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        var cpuCount: natural_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.size)
            )
        }

        var total: Double = 0
        var idle: Double = 0
        for cpu in 0..<Int(cpuCount) {
            for state in 0..<Int(CPU_STATE_MAX) {
                // The counters are unsigned; read as signed they turn negative
                // after some months of uptime.
                let ticks = Double(UInt32(bitPattern: info[cpu * Int(CPU_STATE_MAX) + state]))
                total += ticks
                if state == Int(CPU_STATE_IDLE) { idle += ticks }
            }
        }
        if let previousTicks, total > previousTicks.total {
            let share = (idle - previousTicks.idle) / (total - previousTicks.total)
            cpuUsage = max(0, min(100, (1 - share) * 100))
        }
        previousTicks = (total, idle)
    }

    private func pollMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }

        let pages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let used = Double(pages * UInt64(getpagesize()))
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        if total > 0 { memoryUsage = used / total * 100 }
    }

    private func pollNetwork() {
        guard let current = Self.traffic() else { return }
        let now = Date()
        if let previousTraffic {
            let elapsed = now.timeIntervalSince(previousTraffic.at)
            if elapsed > 0 {
                let moved = Self.moved(from: previousTraffic.bytes, to: current)
                networkDownloadSpeed = Double(moved.received) / elapsed
                networkUploadSpeed = Double(moved.sent) / elapsed
            }
        }
        previousTraffic = (current, now)
    }

    /// Bytes since the last reading. The counters are 32-bit and start over
    /// every 4 GB, which wrapping subtraction takes in its stride.
    nonisolated static func moved(from old: [String: Traffic], to new: [String: Traffic]) -> (received: UInt64, sent: UInt64) {
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (name, now) in new {
            guard let before = old[name] else { continue }
            received += UInt64(now.received &- before.received)
            sent += UInt64(now.sent &- before.sent)
        }
        return (received, sent)
    }

    /// Counters of the real network ports (`en0`, …). Loopback is the Mac
    /// talking to itself, and a VPN's traffic already passes through `en`.
    private static func traffic() -> [String: Traffic]? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var result: [String: Traffic] = [:]
        var next = list
        while let entry = next {
            next = entry.pointee.ifa_next
            // The address may be absent, whatever the import says.
            let address: UnsafeMutablePointer<sockaddr>? = entry.pointee.ifa_addr
            guard let address, address.pointee.sa_family == UInt8(AF_LINK),
                  let data = entry.pointee.ifa_data else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let counters = data.assumingMemoryBound(to: if_data.self).pointee
            result[name] = Traffic(received: counters.ifi_ibytes, sent: counters.ifi_obytes)
        }
        return result
    }
}
