pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: stats

    property real cpuPercent: 0
    property real ramPercent: 0
    property real gpuPercent: 0
    property real storagePercent: 0
    property real batteryPercent: 0
    property bool hasBattery: false
    property string cpuName: "CPU"
    property string gpuName: "GPU"
    property real cpuTempC: NaN
    property real gpuTempC: NaN
    property real ramUsedBytes: 0
    property real ramTotalBytes: 0
    property real storageUsedBytes: 0
    property real storageTotalBytes: 0
    property real batteryPowerWatts: NaN

    // Only poll while something that shows these numbers is on screen (the
    // Dashboard / System pages count themselves in and out). Spawning shells
    // every second for a hidden page is wasted work and a source of hitches.
    property int consumers: 0
    readonly property bool active: consumers > 0
    function acquire() { consumers += 1 }
    function release() { consumers = Math.max(0, consumers - 1) }

    property bool batteryCharging: false
    property string batteryStatus: ""

    property var _prevIdle: 0
    property var _prevTotal: 0

    property Process _hardwareProc: Process {
        command: ["sh", "-c",
            "echo CPU:; sed -n 's/^model name[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo | head -n1; " +
            "echo GPU:; lspci 2>/dev/null | grep -Ei 'vga compatible controller|3d controller|display controller' | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                var section = "", values = { CPU: "", GPU: "" }
                text.split("\n").forEach(function(line) {
                    var marker = line.match(/^(CPU|GPU):$/)
                    if (marker) section = marker[1]
                    else if (section && line.trim()) values[section] = line.trim()
                })
                // A Ryzen CPU's marketing suffix is not its GPU name.
                stats.cpuName = (values.CPU || "CPU").replace(/\s+(with|w\/)\s+radeon.*$/i, "")
                var gpu = (values.GPU || "GPU").replace(/^\S+\s+[^:]+:\s*/, "")
                gpu = gpu.replace(/Advanced Micro Devices, Inc\. \[AMD\/ATI\]\s*/i, "AMD ")
                stats.gpuName = gpu.replace(/\s*\(rev [^)]+\)$/, "")
            }
        }
    }

    // GPU readout used to be re-probed from scratch every single tick: try
    // the sysfs busy-percent file, and if that's not there, shell out to
    // `nvidia-smi` - every second, forever. nvidia-smi in particular is
    // slow to start (it has to spin up NVML each time), typically hundreds
    // of milliseconds, and on a system without a busy-percent sysfs node
    // that fallback fires on literally every tick. A steady stream of
    // NVML-initializing subprocesses once a second is real, sustained
    // contention for anything else that touches the GPU driver - almost
    // certainly why apps (many of which need a GPU context to open a
    // window) were taking visibly longer to launch, and plausibly why
    // suspend was slow too (the kernel has to wait for in-flight processes
    // to actually stop before it can freeze the system, and this
    // guaranteed one was very likely mid-flight at any given moment).
    // Detecting the right method ONCE at startup and reusing it forever
    // cuts that from "one subprocess every second, forever" down to "one
    // extra subprocess ever, the first time".
    property string _gpuMethod: ""   // "sysfs" | "nvidia" | "none" | "" (undetected yet)
    property string _gpuSysfsPath: ""

    property Process _gpuProbeProc: Process {
        command: ["sh", "-c",
            "for d in /sys/class/drm/card*/device; do if [ -r \"$d/gpu_busy_percent\" ]; then echo \"sysfs:$d/gpu_busy_percent\"; exit 0; fi; done; " +
            "if command -v nvidia-smi >/dev/null 2>&1; then echo nvidia; exit 0; fi; " +
            "echo none"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var line = text.trim()
                if (line.indexOf("sysfs:") === 0) {
                    stats._gpuMethod = "sysfs"
                    stats._gpuSysfsPath = line.slice(6)
                } else if (line === "nvidia") {
                    stats._gpuMethod = "nvidia"
                } else {
                    stats._gpuMethod = "none"
                }
            }
        }
    }

    // CPU + RAM: cheap /proc reads, worth keeping at a snappy 1s refresh.
    property Timer _poller: Timer {
        interval: 1000
        running: stats.active
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (stats._gpuMethod === "") stats._gpuProbeProc.running = true
            _fastProc.running = true
        }
    }

    property Process _fastProc: Process {
        command: ["sh", "-c",
            "echo CPU:; head -n1 /proc/stat; " +
            "echo MEM:; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var sections = { CPU: "", MEM: "" }
                var current = ""
                text.split("\n").forEach(function (line) {
                    var m = line.match(/^(CPU|MEM):$/)
                    if (m) { current = m[1]; return }
                    if (current) sections[current] += line + "\n"
                })

                var cpuParts = sections.CPU.trim().split(/\s+/).slice(1).map(Number)
                if (cpuParts.length >= 5) {
                    var idle = cpuParts[3] + cpuParts[4]
                    var total = cpuParts.reduce(function (a, b) { return a + b }, 0)
                    var totalDelta = total - stats._prevTotal
                    var idleDelta = idle - stats._prevIdle
                    if (stats._prevTotal !== 0 && totalDelta > 0) {
                        stats.cpuPercent = Math.max(0, Math.min(100, 100 * (1 - idleDelta / totalDelta)))
                    }
                    stats._prevTotal = total
                    stats._prevIdle = idle
                }

                var total = 0, avail = 0
                sections.MEM.trim().split("\n").forEach(function (l) {
                    var kb = parseInt(l.replace(/[^0-9]/g, ""))
                    if (l.indexOf("MemTotal") === 0) total = kb
                    if (l.indexOf("MemAvailable") === 0) avail = kb
                })
                if (total > 0) stats.ramPercent = Math.max(0, Math.min(100, 100 * (total - avail) / total))
                stats.ramTotalBytes = total * 1024
                stats.ramUsedBytes = (total - avail) * 1024
            }
        }
    }

    // GPU + storage + battery: none of these need 1Hz freshness, so they
    // get their own slower timer instead of riding along on the fast one -
    // that alone would have cut nvidia-smi's call rate 3x even without the
    // caching above.
    property Timer _slowPoller: Timer {
        interval: 3000
        running: stats.active
        repeat: true
        triggeredOnStart: true
        onTriggered: if (stats._gpuMethod !== "") _slowProc.running = true
    }

    property Process _slowProc: Process {
        command: {
            var gpuCmd = stats._gpuMethod === "sysfs"
                ? ("cat \"" + stats._gpuSysfsPath + "\" 2>/dev/null")
                : (stats._gpuMethod === "nvidia"
                    ? "nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null"
                    : "echo 0")
            return ["sh", "-c",
                "echo GPU:; " + gpuCmd + "; " +
                "echo STORAGE:; df -B1 --output=size,avail \"$HOME\" | tail -n1; " +
                "echo BAT:; if ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then b=$(echo /sys/class/power_supply/BAT* | awk '{print $1}'); echo $(cat $b/capacity) $(cat $b/power_now 2>/dev/null || echo 0) $(cat $b/current_now 2>/dev/null || echo 0) $(cat $b/voltage_now 2>/dev/null || echo 0); echo BATSTATUS:; cat $b/status 2>/dev/null; else echo NO_BAT; fi; " +
                "echo CPUTEMP:; for h in /sys/class/hwmon/hwmon*; do n=$(cat $h/name 2>/dev/null); case $n in coretemp|k10temp|zenpower) cat $h/temp1_input 2>/dev/null; break;; esac; done; " +
                "echo GPUTEMP:; for h in /sys/class/hwmon/hwmon*; do [ \"$(cat $h/name 2>/dev/null)\" = amdgpu ] && { cat $h/temp1_input 2>/dev/null; break; }; done; nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1"
            ]
        }
        stdout: StdioCollector {
            onStreamFinished: {
                var sections = { GPU: "", STORAGE: "", BAT: "", BATSTATUS: "", CPUTEMP: "", GPUTEMP: "" }
                var current = ""
                text.split("\n").forEach(function (line) {
                    var m = line.match(/^(GPU|STORAGE|BAT|BATSTATUS|CPUTEMP|GPUTEMP):$/)
                    if (m) { current = m[1]; return }
                    if (current) sections[current] += line + "\n"
                })

                var gpu = parseFloat(sections.GPU.trim())
                if (!isNaN(gpu)) stats.gpuPercent = gpu

                var storage = sections.STORAGE.trim().split(/\s+/).map(Number)
                if (storage.length >= 2 && storage[0] > 0) {
                    stats.storageTotalBytes = storage[0]
                    stats.storageUsedBytes = storage[0] - storage[1]
                    stats.storagePercent = 100 * stats.storageUsedBytes / stats.storageTotalBytes
                }

                var bt = sections.BAT.trim()
                stats.batteryStatus = sections.BATSTATUS.trim()
                stats.batteryCharging = /^charging$/i.test(stats.batteryStatus)
                if (bt === "NO_BAT") {
                    stats.hasBattery = false
                    stats.batteryPercent = 100
                } else {
                    var battery = bt.split(/\s+/)
                    var v = parseFloat(battery[0])
                    if (!isNaN(v)) {
                        stats.hasBattery = true
                        stats.batteryPercent = v
                        var microwatts = parseFloat(battery[1])
                        if (!(microwatts > 0)) {
                            // charge-based gauges report current (uA) and voltage (uV)
                            var ua = parseFloat(battery[2]), uv = parseFloat(battery[3])
                            if (ua > 0 && uv > 0) microwatts = ua * uv / 1000000
                        }
                        stats.batteryPowerWatts = microwatts > 0 ? microwatts / 1000000 : NaN
                    }
                }
                var cpuTemp = parseFloat(sections.CPUTEMP.trim())
                if (!isNaN(cpuTemp)) stats.cpuTempC = cpuTemp > 1000 ? cpuTemp / 1000 : cpuTemp
                var gpuTemp = parseFloat(sections.GPUTEMP.trim())
                if (!isNaN(gpuTemp)) stats.gpuTempC = gpuTemp > 1000 ? gpuTemp / 1000 : gpuTemp
            }
        }
    }

    Component.onCompleted: _hardwareProc.running = true
}
