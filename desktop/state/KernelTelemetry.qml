import QtQuick
import Quickshell.Io

// Low-level, read-only kernel telemetry shared by the desktop state modules.
// A single persistent reader avoids repeatedly forking shells and utilities.
Item {
    id: root

    required property var shell

    property int cpuPercent: 0
    property int memoryPercent: 0
    property real networkBytes: -1
    property bool capsLock: false
    property bool capsLockKnown: false

    Process {
        id: reader

        running: !root.shell.isIdle
        command: ["python3", "-u", "-c",
            "import glob,time\n"
            + "def cpu_sample():\n"
            + "    fields=[int(v) for v in open('/proc/stat').readline().split()[1:]]\n"
            + "    idle=fields[3]+(fields[4] if len(fields)>4 else 0)\n"
            + "    return sum(fields[:8]),idle\n"
            + "def mem_percent():\n"
            + "    vals={}\n"
            + "    for line in open('/proc/meminfo'):\n"
            + "        key,value=line.split(':',1)\n"
            + "        vals[key]=int(value.split()[0])\n"
            + "    total=vals.get('MemTotal',0); avail=vals.get('MemAvailable',0)\n"
            + "    return round((total-avail)*100/total) if total else 0\n"
            + "def net_bytes():\n"
            + "    total=0\n"
            + "    for line in open('/proc/net/dev').read().splitlines()[2:]:\n"
            + "        name,data=line.split(':',1)\n"
            + "        if name.strip()!='lo':\n"
            + "            fields=data.split(); total+=int(fields[0])+int(fields[8])\n"
            + "    return total\n"
            + "def caps_state(paths):\n"
            + "    for path in paths:\n"
            + "        try:\n"
            + "            if int(open(path).read().strip() or '0'):\n"
            + "                return 1\n"
            + "        except (OSError,ValueError):\n"
            + "            pass\n"
            + "    return 0\n"
            + "prev_total,prev_idle=cpu_sample(); prev_caps=None\n"
            + "next_net=next_led_scan=0.0; next_stats=time.monotonic()+1.0; led_paths=[]\n"
            + "while True:\n"
            + "    now=time.monotonic()\n"
            + "    if now>=next_led_scan:\n"
            + "        led_paths=glob.glob('/sys/class/leds/*::capslock/brightness')\n"
            + "        next_led_scan=now+5.0\n"
            + "    caps=caps_state(led_paths)\n"
            + "    if led_paths and caps!=prev_caps:\n"
            + "        print('C|%d'%caps,flush=True); prev_caps=caps\n"
            + "    if now>=next_net:\n"
            + "        print('N|%d'%net_bytes(),flush=True); next_net=now+1.0\n"
            + "    if now>=next_stats:\n"
            + "        total,idle=cpu_sample(); dt=total-prev_total; di=idle-prev_idle\n"
            + "        cpu=round((dt-di)*100/dt) if dt>0 else 0\n"
            + "        print('S|%d|%d'%(max(0,min(100,cpu)),mem_percent()),flush=True)\n"
            + "        prev_total,prev_idle=total,idle; next_stats=now+5.0\n"
            + "    time.sleep(0.1)\n"]

        stdout: SplitParser {
            onRead: function(line) {
                const fields = line.trim().split("|");
                if (fields[0] === "C" && fields.length === 2) {
                    root.capsLock = fields[1] === "1";
                    root.capsLockKnown = true;
                } else if (fields[0] === "N" && fields.length === 2) {
                    const bytes = parseFloat(fields[1]);
                    if (!isNaN(bytes))
                        root.networkBytes = bytes;
                } else if (fields[0] === "S" && fields.length === 3) {
                    const cpu = parseInt(fields[1], 10);
                    const memory = parseInt(fields[2], 10);
                    if (!isNaN(cpu))
                        root.cpuPercent = cpu;
                    if (!isNaN(memory))
                        root.memoryPercent = memory;
                }
            }
        }

        onRunningChanged: {
            if (!running && !root.shell.isIdle)
                reviveTimer.restart();
        }
    }

    Timer {
        id: reviveTimer

        interval: 3000
        onTriggered: {
            if (!root.shell.isIdle) {
                reader.running = false;
                reader.running = true;
            }
        }
    }
}
