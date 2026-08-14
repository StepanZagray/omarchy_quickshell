import QtQuick
import Quickshell.Services.Pipewire

Item {
    id: root

    required property var shell

    readonly property var _defaultSink: Pipewire.defaultAudioSink
    readonly property var _defaultSource: Pipewire.defaultAudioSource
    readonly property var _sinkNodes: Pipewire.nodes.values.filter((node) => {
        return node.audio && node.isSink && !node.isStream;
    })
    readonly property int audioVol: _defaultSink && _defaultSink.audio
                                    ? Math.round(_defaultSink.audio.volume * 100)
                                    : 0
    readonly property bool audioMuted: _defaultSink && _defaultSink.audio
                                       ? _defaultSink.audio.muted
                                       : false
    readonly property string audioIcon: {
        if (root.audioMuted)
            return shell.icoMute;
        if (root.audioVol <= 0)
            return shell.icoVol1;
        if (root.audioVol < 50)
            return shell.icoVol2;
        return shell.icoVol3;
    }
    readonly property var audioSinks: _sinkNodes.map((node) => {
        return {
            "id": String(node.id),
            "name": node.description || node.nickname || node.name,
            "isDefault": !!root._defaultSink && node.id === root._defaultSink.id
        };
    })
    readonly property string audioDefaultSink: _defaultSink ? String(_defaultSink.id) : ""

    function setDefaultSink(id) {
        const numericId = parseInt(id, 10);
        const sink = root._sinkNodes.find((node) => {
            return node.id === numericId;
        });
        if (sink)
            Pipewire.preferredDefaultAudioSink = sink;
    }

    function setVolume(pct) {
        if (!root._defaultSink || !root._defaultSink.audio)
            return;
        const clamped = Math.max(0, Math.min(150, Math.round(pct)));
        root._defaultSink.audio.volume = clamped / 100;
    }

    function toggleMute() {
        if (!root._defaultSink || !root._defaultSink.audio)
            return null;
        const muted = !root._defaultSink.audio.muted;
        root._defaultSink.audio.muted = muted;
        return muted;
    }

    function toggleMicrophoneMute() {
        if (!root._defaultSource || !root._defaultSource.audio)
            return null;
        const muted = !root._defaultSource.audio.muted;
        root._defaultSource.audio.muted = muted;
        return muted;
    }

    PwObjectTracker {
        objects: Pipewire.nodes.values.filter((node) => {
            return node.audio && !node.isStream;
        })
    }
}
