pragma Singleton
import QtQuick
import Quickshell.Io

// GPS-ish weather via IP geolocation. There's no real GPS on a desktop, so
// this uses ip-api.com to resolve an approximate lat/lon + city from the
// machine's public IP, then Open-Meteo (no API key required) for current
// conditions at that location. Both are plain HTTPS GETs via curl, kept
// consistent with how the rest of the shell talks to external processes.
QtObject {
    id: weather

    property real tempF: 0
    property string condition: ""
    property string cityName: ""
    property string iconGlyph: "󰖐"
    property bool ready: false

    property Timer _poller: Timer {
        interval: 15 * 60 * 1000 // 15 minutes - weather doesn't need to be second-fresh
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: weather.refresh()
    }

    function refresh() { _locateProc.running = true }

    property Process _locateProc: Process {
        command: ["sh", "-c", "curl -fsS 'http://ip-api.com/json/?fields=lat,lon,city' --max-time 5"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var loc = JSON.parse(text)
                    if (loc.lat !== undefined && loc.lon !== undefined) {
                        weather.cityName = loc.city || ""
                        _weatherProc.command = ["sh", "-c",
                            "curl -fsS 'https://api.open-meteo.com/v1/forecast?latitude=" + loc.lat +
                            "&longitude=" + loc.lon +
                            "&current=temperature_2m,weather_code&temperature_unit=fahrenheit' --max-time 5"]
                        _weatherProc.running = true
                    }
                } catch (e) {}
            }
        }
    }

    property Process _weatherProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text)
                    var cur = data.current
                    if (cur) {
                        weather.tempF = cur.temperature_2m
                        var m = weather._describeCode(cur.weather_code)
                        weather.condition = m.text
                        weather.iconGlyph = m.icon
                        weather.ready = true
                    }
                } catch (e) {}
            }
        }
    }

    // WMO weather codes (used by Open-Meteo) collapsed into the icon set
    // already in use elsewhere in the shell.
    function _describeCode(code) {
        if (code === 0) return { text: "Clear", icon: "󰖙" }
        if (code <= 2) return { text: "Partly Cloudy", icon: "󰖕" }
        if (code === 3) return { text: "Overcast", icon: "󰖐" }
        if (code === 45 || code === 48) return { text: "Fog", icon: "󰖑" }
        if (code >= 51 && code <= 57) return { text: "Drizzle", icon: "󰖗" }
        if (code >= 61 && code <= 67) return { text: "Rain", icon: "󰖖" }
        if (code >= 71 && code <= 77) return { text: "Snow", icon: "󰖘" }
        if (code >= 80 && code <= 82) return { text: "Showers", icon: "󰖖" }
        if (code >= 85 && code <= 86) return { text: "Snow Showers", icon: "󰖘" }
        if (code >= 95) return { text: "Thunderstorm", icon: "󰙾" }
        return { text: "Unknown", icon: "󰖐" }
    }
}

