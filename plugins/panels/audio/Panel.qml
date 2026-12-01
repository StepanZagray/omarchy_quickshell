import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Ui
import qs.Commons
import "Model.js" as Model

Panel {
  id: root
  moduleName: "omarchy.audio"
  ipcTarget: "omarchy.audio"

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var mediaService: bar?.shell?.firstPartyServiceFor("omarchy.media")
  readonly property var activeMediaPlayer: mediaService ? mediaService.activePlayer : null

  readonly property var candidateSinks: {
    var list = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isSink && !n.isStream) list.push(n)
    }
    return list
  }

  // Source classification may depend on metadata that only exists after a
  // PwObjectTracker binds the node. Track the broad structural candidates
  // first, then narrow the visible list once their audio metadata is ready.
  readonly property var sourceTrackCandidates: Model.sourceTrackCandidates(nodes)

  readonly property var candidateSources: {
    var list = []
    for (var i = 0; i < sourceTrackCandidates.length; i++) {
      var n = sourceTrackCandidates[i]
      if (isAudioSource(n)) list.push(n)
    }
    return list
  }

  readonly property var candidateStreams: {
    var list = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (!n || !n.isStream || !isPlaybackStream(n)) continue
      // A tuning's output is a playback stream too, but it is the processing
      // itself rather than an application, so it does not belong in the list.
      if (String(n.name || "").indexOf("omarchy_speaker_tuning") === 0) continue
      list.push(n)
    }
    return list
  }

  property var sinkAvailability: ({})
  property bool sinkAvailabilityLoaded: false

  // Identify true playback streams without reading node.properties here:
  // PwNode.properties is invalid until the node is bound, and reading it while
  // capture streams are appearing (for example, when Voxtype starts recording)
  // can destabilize Quickshell's Pipewire service. Quickshell versions differ
  // in how `type` is exposed (media.class, enum name, or numeric enum), but
  // playback streams consistently accept audio input from clients and publish
  // `isSink: true`; capture streams publish as stream sources.
  function isPlaybackStream(node) {
    return Model.isPlaybackStream(node)
  }

  function isAudioSource(node) {
    return Model.isAudioSource(node)
  }

  property var cachedAudioSinks: []
  property var cachedAudioSources: []

  readonly property var rawAudioSinks: {
    var list = []
    for (var i = 0; i < candidateSinks.length; i++)
      if (sinkAvailable(candidateSinks[i])) list.push(candidateSinks[i])
    // The default sink leads the list so the current output reads at the top;
    // selectedIndex indexes this same order, so keyboard nav follows along.
    if (sink) {
      var at = list.indexOf(sink)
      if (at > 0) list.splice(at, 1)
      if (at !== 0) list.unshift(sink)
    }
    return list
  }

  readonly property var rawAudioSources: {
    var list = candidateSources.slice()
    // Same hoist as rawAudioSinks: current input first, rest in stable order.
    if (source) {
      var at = list.indexOf(source)
      if (at > 0) list.splice(at, 1)
      if (at !== 0) list.unshift(source)
    }
    return list
  }

  readonly property var audioSinks: rawAudioSinks.length > 0 ? rawAudioSinks : cachedAudioSinks
  readonly property var audioSources: rawAudioSources.length > 0 ? rawAudioSources : cachedAudioSources

  readonly property var audioStreams: {
    var list = []
    for (var i = 0; i < candidateStreams.length; i++)
      if (candidateStreams[i].audio) list.push(candidateStreams[i])
    return list
  }

  // Feed Repeaters with panel-local snapshots instead of the live PipeWire
  // model. PipeWire can remove nodes while Quickshell is dispatching the
  // removal signal; rebuilding a Repeater from that signal path has crashed
  // in Quickshell's PipeWire service. The snapshot timer lets that mutation
  // settle first, and closed panels keep their repeaters detached entirely.
  property var displayAudioSinks: []
  property var displayAudioSources: []
  property var displayAudioStreams: []

  // A DSP sink -- a speaker tuning, or EasyEffects -- can be the selected output
  // without being where loudness lives: changing its volume alters the level going
  // *into* the processing, so the slider would move while the speakers did not,
  // and on a chain with a limiter it would change the tone as well.
  //
  // omarchy-audio-output-sink resolves the *current* default output through any
  // such sink to the physical one, which is the same definition the volume keys
  // and the output switcher use. Resolving the default (rather than "whatever a
  // tuning fronts") is what keeps this correct when headphones or HDMI are
  // selected while a tuning still exists.
  property string volumeSinkName: ""

  // Carry sub-notch touchpad deltas between wheel events.
  property real wheelAccumulator: 0

  readonly property var volumeSink: {
    if (volumeSinkName === "" || !sink) return sink
    if (volumeSinkName === String(sink.name)) return sink
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isSink && !n.isStream && String(n.name) === volumeSinkName && n.audio)
        return n
    }
    return sink
  }

  // Re-resolve whenever the selected output changes; the timer below is only a
  // safety net for the tuning being applied or removed underneath us.
  onSinkChanged: resolveVolumeSink()

  function resolveVolumeSink() {
    if (!volumeSinkProc.running) volumeSinkProc.running = true
  }

  readonly property real outputVolume: volumeSink && volumeSink.audio ? volumeSink.audio.volume : 0
  readonly property bool outputMuted: volumeSink && volumeSink.audio ? volumeSink.audio.muted : false
  readonly property real inputVolume: source && source.audio ? source.audio.volume : 0
  readonly property bool inputMuted: source && source.audio ? source.audio.muted : false

  onRawAudioSinksChanged: if (rawAudioSinks.length > 0) cachedAudioSinks = rawAudioSinks
  onRawAudioSourcesChanged: if (rawAudioSources.length > 0) cachedAudioSources = rawAudioSources

  // Single cursor model shared by keyboard and mouse. Sections:
  //   "output"  — output slider + sink device list
  //   "input"   — input slider + source device list
  //   "streams" — per-app playback streams
  // selectedIndex semantics within a section:
  //   -1            → on the slider row (h/l adjusts volume, m/Enter mute)
  //   0..N-1        → on the Nth device/stream row
  // Visuals derive from each target's hasCursor/current state, never directly
  // from containsMouse — that's what keeps the highlight unique across
  // keyboard + mouse like wifi does. Sliders use InteractiveContainer paint;
  // selectable device rows keep ListItem selection paint.
  property string focusSection: "output"
  property int selectedIndex: -1
  property bool cursorActive: false

  // The device/stream row under the cursor, by PipeWire node id (null while
  // the cursor sits on a slider or the header). selectedIndex stays the
  // arithmetic handle for j/k, but a list refresh re-resolves it from this id,
  // so hoisting a new default device to the top does not leave the cursor on
  // whichever node slid into the old index. Rows paint hasCursor from the id
  // too, which keeps the rail on the same device while the list reorders.
  property var cursorNodeId: null

  function sectionList(section) {
    if (section === "output") return displayAudioSinks
    if (section === "input") return displayAudioSources
    if (section === "streams") return displayAudioStreams
    return []
  }

  function indexOfNodeId(list, id) {
    for (var i = 0; i < list.length; i++)
      if (list[i] && list[i].id === id) return i
    return -1
  }

  function syncCursorNodeId() {
    var list = sectionList(focusSection)
    var n = selectedIndex >= 0 && selectedIndex < list.length ? list[selectedIndex] : null
    cursorNodeId = n ? n.id : null
  }

  onSelectedIndexChanged: syncCursorNodeId()
  onFocusSectionChanged: syncCursorNodeId()

  function rowHasCursor(section, node) {
    return cursorActive && focusSection === section && selectedIndex >= 0
      && !!node && cursorNodeId !== null && node.id === cursorNodeId
  }

  // "header" is a virtual section for the hero output mute toggle; it sits
  // above the output section so the speaker can be muted from the keyboard.
  readonly property bool headerHasCursor: cursorActive && focusSection === "header"
  // Only channels that actually exist get a vote. A box with no default source
  // would otherwise report "input unmuted" forever, leaving the hero switch
  // able to mute but never to unmute.
  readonly property bool hasOutput: !!(volumeSink && volumeSink.audio)
  readonly property bool hasInput: !!(source && source.audio)
  readonly property bool anyAudible: (hasOutput && !outputMuted) || (hasInput && !inputMuted)
  readonly property string toggleHint: anyAudible ? "Mute" : "Unmute"

  function sectionCount(section) {
    if (section === "output") return displayAudioSinks.length
    if (section === "input") return displayAudioSources.length
    if (section === "streams") return displayAudioStreams.length
    return 0
  }

  function sectionVisible(section) {
    if (section === "output") return displayAudioSinks.length > 0 || !!sink
    if (section === "input") return displayAudioSources.length > 0 || !!source
    if (section === "streams") return displayAudioStreams.length > 0
    return false
  }

  function sectionHasSlider(section) {
    if (section === "output") return !!sink
    if (section === "input") return !!source
    return false  // stream rows carry their own sliders inline; not a section-level slider
  }

  // Order of visible sections, recomputed reactively so dropping a section
  // (e.g. no input devices) doesn't leave the cursor pointing at it.
  readonly property var visibleSections: {
    var list = []
    if (sectionVisible("output")) list.push("output")
    if (sectionVisible("input")) list.push("input")
    if (sectionVisible("streams")) list.push("streams")
    return list
  }

  function moveCursor(delta) {
    var sections = visibleSections
    if (sections.length === 0) return
    if (focusSection === "header") {
      if (delta > 0) { focusSection = sections[0]; selectedIndex = sectionHasSlider(sections[0]) ? -1 : 0 }
      return
    }
    var sIdx = sections.indexOf(focusSection)
    if (sIdx < 0) { focusSection = sections[0]; selectedIndex = sectionHasSlider(focusSection) ? -1 : 0; return }

    var idx = selectedIndex
    var max = sectionCount(focusSection) - 1  // last device index
    var hasSlider = sectionHasSlider(focusSection)
    var floor = hasSlider ? -1 : 0  // -1 = slider row

    if (delta > 0) {
      if (idx < max) { selectedIndex = idx + 1; return }
      // Fall through to next section.
      if (sIdx < sections.length - 1) {
        focusSection = sections[sIdx + 1]
        selectedIndex = sectionHasSlider(focusSection) ? -1 : 0
      }
    } else {
      if (idx > floor) { selectedIndex = idx - 1; return }
      // Escape upward.
      if (sIdx > 0) {
        focusSection = sections[sIdx - 1]
        var prevMax = sectionCount(focusSection) - 1
        selectedIndex = prevMax >= 0 ? prevMax : (sectionHasSlider(focusSection) ? -1 : 0)
      } else {
        focusSection = "header"
      }
    }
  }

  function setHeaderCursor() {
    cursorActive = true
    focusSection = "header"
    selectedIndex = -1
  }

  function moveSection(delta) {
    var sections = visibleSections
    if (sections.length === 0) return
    var current = sections.indexOf(focusSection)
    if (current < 0) current = delta > 0 ? -1 : 0
    var next = (current + delta + sections.length) % sections.length
    focusSection = sections[next]
    selectedIndex = sectionHasSlider(focusSection) ? -1 : 0
    cursorActive = true
  }

  // Adjust the slider associated with the focused section. Output and
  // input sliders are real volume controls; on stream rows h/l adjusts
  // that stream's volume (so keyboard parity with the inline slider).
  // For device rows (selectedIndex >= 0 in output/input) h/l is a no-op
  // — the cursor is on a discrete row, not on the slider, and silently
  // moving the global slider would surprise the user.
  function adjustVolume(delta) {
    if (focusSection === "output" && selectedIndex === -1) {
      setOutputVolume(outputVolume + delta)
      return
    }
    if (focusSection === "input" && selectedIndex === -1) {
      setInputVolume(inputVolume + delta)
      return
    }
    if (focusSection === "streams" && selectedIndex >= 0 && selectedIndex < displayAudioStreams.length) {
      var s = displayAudioStreams[selectedIndex]
      if (s && s.audio) s.audio.volume = Math.max(0, Math.min(1.5, s.audio.volume + delta))
    }
  }

  // Enter/Space: activate whatever the cursor is on.
  function activateCursor() {
    if (focusSection === "header") { toggleAllMuted(); return }
    if (focusSection === "output") {
      if (selectedIndex === -1) { toggleOutputMute(); return }
      var sink = displayAudioSinks[selectedIndex]
      if (sink) setDefaultSink(sink)
      return
    }
    if (focusSection === "input") {
      if (selectedIndex === -1) { toggleInputMute(); return }
      var src = displayAudioSources[selectedIndex]
      if (src) setDefaultSource(src)
      return
    }
    if (focusSection === "streams" && selectedIndex >= 0) {
      var st = displayAudioStreams[selectedIndex]
      if (st && st.audio) st.audio.muted = !st.audio.muted
    }
  }

  onOpenedChanged: {
    if (opened) {
      refreshDisplayAudioModels()
      var sections = visibleSections
      focusSection = sections.length > 0 ? sections[0] : "header"
      selectedIndex = sections.length > 0 && sectionHasSlider(focusSection) ? -1 : 0
      cursorActive = false
      Qt.callLater(resetScroll)
    } else {
      // Freeze the lists for the close glitch: stop pending refreshes now, but
      // keep the rows until the panel has finished leaving (panel.onVisibleChanged).
      audioModelRefreshTimer.stop()
    }
  }

  // Clamp / repair the cursor whenever any list refreshes underneath us.
  onAudioSinksChanged: scheduleDisplayAudioModelRefresh()
  onAudioSourcesChanged: scheduleDisplayAudioModelRefresh()
  onAudioStreamsChanged: scheduleDisplayAudioModelRefresh()

  function listSnapshot(list) {
    return Model.listSnapshot(list)
  }

  function refreshDisplayAudioModels() {
    if (!opened) return
    var keepId = cursorNodeId
    var keepSection = focusSection
    displayAudioSinks = listSnapshot(audioSinks)
    displayAudioSources = listSnapshot(audioSources)
    displayAudioStreams = listSnapshot(audioStreams)
    syncRowModel(sinkRowModel, displayAudioSinks)
    syncRowModel(sourceRowModel, displayAudioSources)
    syncRowModel(streamRowModel, displayAudioStreams)
    // Follow the cursored node to its new position; only fall back to the
    // index clamp when that node is gone.
    if (keepId !== null && keepSection === focusSection && selectedIndex >= 0) {
      var at = indexOfNodeId(sectionList(focusSection), keepId)
      if (at >= 0) {
        selectedIndex = at
        return
      }
    }
    clampCursor()
    syncCursorNodeId()
  }

  function rowKey(node) {
    return node && node.id !== undefined ? String(node.id) : ""
  }

  // Diff the keyed row model against a fresh snapshot with insert/remove/move,
  // so surviving rows keep their delegates (rails, sliders, hover state) and
  // the Column move transition slides them instead of rebuilding the list.
  function syncRowModel(model, list) {
    var oldKeys = []
    for (var i = 0; i < model.count; i++) oldKeys.push(model.get(i).nodeKey)
    var newKeys = []
    for (var j = 0; j < list.length; j++) newKeys.push(rowKey(list[j]))
    var ops = Model.planListSync(oldKeys, newKeys)
    for (var k = 0; k < ops.length; k++) {
      var op = ops[k]
      if (op.op === "remove") model.remove(op.index, 1)
      else if (op.op === "move") model.move(op.from, op.to, 1)
      else model.insert(op.index, { nodeKey: op.key, node: list[op.index] })
    }
    for (var r = 0; r < list.length && r < model.count; r++)
      if (model.get(r).node !== list[r]) model.setProperty(r, "node", list[r])
  }

  function scheduleDisplayAudioModelRefresh() {
    if (!opened) return
    audioModelRefreshTimer.restart()
  }

  function clearDisplayAudioModels() {
    audioModelRefreshTimer.stop()
    sinkRowModel.clear()
    sourceRowModel.clear()
    streamRowModel.clear()
    displayAudioSinks = []
    displayAudioSources = []
    displayAudioStreams = []
    cursorNodeId = null
  }

  ListModel { id: sinkRowModel }
  ListModel { id: sourceRowModel }
  ListModel { id: streamRowModel }

  // Keep the keyboard-focused row inside the visible viewport of the
  // ScrollView. Each cursor target (slider rows, SinkRow, SourceRow,
  // StreamRow) calls this when it gains hasCursor. Without it, j/k can
  // walk the selection off-screen — wifi uses ListView.positionViewAtIndex
  // for this; we don't have that affordance with a multi-section Column.
  function resetScroll() {
    if (!scrollArea) return
    scrollAnimation.stop()
    var flick = scrollArea.contentItem
    if (flick && flick.contentY !== undefined) flick.contentY = 0
  }

  // Ease the viewport to y (OutCubic, one animation beat) instead of jumping.
  // Successive j/k presses retarget from the pending destination.
  function scrollTo(y) {
    var flick = scrollArea ? scrollArea.contentItem : null
    if (!flick || flick.contentY === undefined) return
    if (scrollAnimation.running && Math.abs(scrollAnimation.to - y) < 0.5) return
    scrollAnimation.stop()
    if (Math.abs(flick.contentY - y) < 0.5) return
    scrollAnimation.from = flick.contentY
    scrollAnimation.to = y
    scrollAnimation.start()
  }

  NumberAnimation {
    id: scrollAnimation
    target: scrollArea ? scrollArea.contentItem : null
    property: "contentY"
    duration: Style.animationDuration
    easing.type: Easing.OutCubic
  }

  // Rows report hasCursor from inside binding updates, where a cursor move can
  // briefly pass through an intermediate row; scroll once, to the last one.
  property var pendingCursorItem: null

  function ensureCursorVisible(item) {
    pendingCursorItem = item
    Qt.callLater(flushCursorVisible)
  }

  function flushCursorVisible() {
    var item = pendingCursorItem
    pendingCursorItem = null
    if (!item || !scrollArea || !item.hasCursor) return
    var flick = scrollArea.contentItem
    if (!flick || flick.contentY === undefined) return
    var margin = 6
    var maxY = Math.max(0, (flick.contentHeight || 0) - flick.height)
    if (maxY <= Style.space(24) || (root.focusSection === "output" && root.selectedIndex === -1)) {
      scrollTo(0)
      return
    }
    var pt = item.mapToItem(flick.contentItem || flick, 0, 0)
    var top = pt.y
    var bottom = top + (item.height || 0)
    var viewTop = scrollAnimation.running ? scrollAnimation.to : flick.contentY
    var viewBottom = viewTop + flick.height
    if (top < viewTop + margin) scrollTo(Math.max(0, Math.min(maxY, top - margin)))
    else if (bottom > viewBottom - margin)
      scrollTo(Math.max(0, Math.min(maxY, bottom + margin - flick.height)))
  }

  function clampCursor() {
    var sections = visibleSections
    if (!sections || !sections.length) return
    // "header" is virtual and never appears in visibleSections, so it has to
    // be let through: muting republishes the PipeWire snapshot, and clamping
    // would knock the cursor off the hero switch on every toggle.
    if (focusSection === "header") return
    if (sections.indexOf(focusSection) < 0) {
      focusSection = visibleSections[0]
      selectedIndex = sectionHasSlider(focusSection) ? -1 : 0
      return
    }
    var count = sectionCount(focusSection)
    var hasSlider = sectionHasSlider(focusSection)
    var floor = hasSlider ? -1 : 0
    if (selectedIndex > count - 1) selectedIndex = Math.max(floor, count - 1)
    if (selectedIndex < floor) selectedIndex = floor
  }

  function outputIcon(volume) {
    // Match the old Waybar pulseaudio glyph set. The Material Design speaker
    // icons render visually smaller in JetBrainsMono Nerd Font.
    if (!sink || !sink.audio) return ""
    if (isHeadphones(sink)) return "󰋋"
    if (outputMuted) return ""
    var v = volume === undefined ? outputVolume : volume
    if (v >= 0.67) return ""
    if (v >= 0.34) return ""
    if (v > 0) return ""
    return ""
  }

  function inputIcon() {
    if (!source || !source.audio) return "󰍭"
    return inputMuted ? "󰍭" : "󰍬"
  }

  // Playful mood-name for a given output volume. Mirrors the brightness
  // panel's brightnessName ladder; bands are wide enough that small
  // tweaks don't rename the room you're in.
  function outputVolumeName(volume, muted) {
    return Model.outputVolumeName(volume, muted)
  }

  function setOutputVolume(v) {
    if (!volumeSink || !volumeSink.audio) return outputVolume
    var volume = Math.max(0, Math.min(1, v))
    volumeSink.audio.volume = volume
    return volume
  }

  function showVolumeOsd(volume) {
    if (!bar || !bar.shell) return
    bar.shell.summon("omarchy.osd", JSON.stringify({
      icon: outputIcon(volume),
      value: Math.round(volume * 100)
    }))
  }

  function setInputVolume(v) {
    if (!source || !source.audio) return
    source.audio.volume = Math.max(0, Math.min(1, v))
  }

  function toggleOutputMute() {
    if (volumeSink && volumeSink.audio) volumeSink.audio.muted = !volumeSink.audio.muted
  }

  function toggleInputMute() {
    if (source && source.audio) source.audio.muted = !source.audio.muted
  }

  // The hero switch is the whole panel's on/off, so it carries both channels
  // at once. It reads as on while anything is still audible, which keeps
  // muting a single channel from the row below flipping the master switch.
  function toggleAllMuted() {
    var mute = anyAudible
    if (hasOutput) volumeSink.audio.muted = mute
    if (hasInput) source.audio.muted = mute
  }

  function setDefaultSink(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSink = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached([
        "omarchy-audio-output-set-default",
        String(node.id),
        String(node.name)
      ])
    }
  }

  function setDefaultSource(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSource = node
    if (node.id !== undefined && node.name) {
      Quickshell.execDetached([
        "omarchy-audio-input-set-default",
        String(node.id),
        String(node.name)
      ])
    }
  }

  function sinkAvailable(node) {
    if (!node || !node.name || !sinkAvailabilityLoaded) return true
    var name = String(node.name)
    return sinkAvailability[name] !== false
  }

  function updateSinkAvailability(raw) {
    sinkAvailability = Model.parseSinkAvailability(raw)
    sinkAvailabilityLoaded = true
  }

  function friendlyDeviceLabel(text) {
    return Model.friendlyDeviceLabel(text)
  }

  function nodeLabel(node) {
    return Model.nodeLabel(node)
  }

  function nodeProps(node) {
    return Model.nodeProps(node)
  }

  function isHeadphones(node) {
    return Model.isHeadphones(node)
  }

  function sinkGlyph(node) {
    return Model.sinkGlyph(node)
  }

  function sourceGlyph(node) {
    return Model.sourceGlyph(node)
  }

  function friendlyStreamLabel(label) {
    return Model.friendlyStreamLabel(label)
  }

  function streamLabelKey(label) {
    return Model.streamLabelKey(label)
  }

  function streamLabelIsGeneric(label) {
    return Model.streamLabelIsGeneric(label)
  }

  function rawStreamLabel(node) {
    return Model.rawStreamLabel(node)
  }

  function mprisPlayerLabel(player) {
    return Model.mprisPlayerLabel(player)
  }

  function mprisPlayerIsProxy(player) {
    return Model.mprisPlayerIsProxy(player)
  }

  function streamRepresentsMprisPlayer(streamLabel, playerLabel) {
    return Model.streamRepresentsMprisPlayer(streamLabel, playerLabel)
  }

  function mprisLabelsFor(predicate) {
    return Model.mprisLabelsFor(mprisPlayers, predicate)
  }

  function matchingMprisStreamLabel(label) {
    return Model.matchingMprisStreamLabel(label, mprisPlayers)
  }

  function unmatchedMprisStreamLabel(label) {
    // Spotify exposes its PipeWire stream as "audio-src". For generic stream
    // names, use the one MPRIS player not already represented by another audio
    // stream (e.g. Chromium, or ALSA apps like cliamp).
    return Model.unmatchedMprisStreamLabel(label, mprisPlayers, displayAudioStreams)
  }

  function streamLabel(node) {
    return Model.streamLabel(node, mprisPlayers, displayAudioStreams)
  }

  function streamRepresentsPlayer(node, player) {
    return Model.streamRepresentsPlayer(node, player, mprisPlayers, displayAudioStreams)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  PwObjectTracker { objects: root.candidateSinks }
  PwObjectTracker { objects: root.sourceTrackCandidates }
  PwObjectTracker { objects: root.audioStreams }

  PwNodePeakMonitor {
    id: inputPeakMonitor
    node: root.source
    enabled: root.opened && !!root.source
  }

  Process {
    id: sinkAvailabilityProc
    command: ["omarchy-audio-sink-availability"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateSinkAvailability(text)
    }
  }

  Process {
    id: volumeSinkProc
    command: ["omarchy-audio-output-sink"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.volumeSinkName = String(text).trim()
    }
  }

  Timer {
    interval: 5000
    running: root.opened
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!sinkAvailabilityProc.running) sinkAvailabilityProc.running = true
  }

  // Runs whether or not the panel is open: the bar shows and scrolls the output
  // volume too, so an unresolved sink there would read and change the virtual
  // tuning sink instead of the speakers.
  Timer {
    interval: 15000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.resolveVolumeSink()
  }

  Timer {
    id: audioModelRefreshTimer
    interval: 75
    repeat: false
    onTriggered: root.refreshDisplayAudioModels()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.outputIcon()
    iconOffsetX: -Style.space(1)
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleAllMuted()
      else root.toggle()
    }

    onWheelMoved: function(delta) {
      if (!root.hasOutput) return
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      var volume = root.setOutputVolume(root.outputVolume + wheel.steps * 0.05)
      root.showVolumeOsd(volume)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panelColumn.implicitHeight, Style.space(560))

    // The lists stay populated through the close glitch and are detached only
    // once the panel has fully left, so it never empties itself on the way out.
    onVisibleChanged: if (!visible && !root.opened) root.clearDisplayAudioModels()

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.adjustVolume(dx * 0.05)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        // 'm' mutes whatever the cursor is on: focused section's slider
        // for output/input, the focused stream for streams.
        if (t === "m" || t === "M") {
          if (!root.cursorActive) return
          if (root.focusSection === "streams" && root.selectedIndex >= 0
              && root.selectedIndex < root.displayAudioStreams.length) {
            var s = root.displayAudioStreams[root.selectedIndex]
            if (s && s.audio) s.audio.muted = !s.audio.muted
          } else if (root.focusSection === "input") {
            root.toggleInputMute()
          } else {
            root.toggleOutputMute()
          }
        }
      }

      ScrollView {
        id: scrollArea
        anchors.fill: parent
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: panelColumn.implicitHeight > height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        Binding {
          target: scrollArea.contentItem
          property: "interactive"
          value: panelColumn.implicitHeight > scrollArea.height
        }

        Column {
          id: panelColumn
          width: scrollArea.availableWidth
          spacing: Style.space(14)

          // ---------- Hero: speaker icon · title/status ----------
          PanelHero {
            id: hero
            width: parent.width
            title: "Audio"
            meta: root.outputVolumeName(
              outputSliderRow.sliderItem && outputSliderRow.sliderItem.dragging
                ? outputSliderRow.sliderItem.liveValue : root.outputVolume,
              root.outputMuted
            )
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            iconOpacity: root.outputMuted ? 0.5 : 1.0
            // Status only — the switch owns muting, mouse and keyboard alike.
            // Fixed to the widest glyph in the set, left-aligned so the speaker
            // body stays put: PanelHero anchors the title to the icon's right
            // edge, so a glyph-width icon would shove the title on every volume
            // band change.
            iconComponent: Component {
              Text {
                id: heroIcon
                // Measured with Text probes rather than TextMetrics: the probes
                // go through the same font fallback the icon renders with.
                width: Math.ceil(Math.max(glyphProbeHigh.implicitWidth, glyphProbeMid.implicitWidth,
                                          glyphProbeLow.implicitWidth, glyphProbeMuted.implicitWidth,
                                          glyphProbePhones.implicitWidth))
                horizontalAlignment: Text.AlignLeft
                text: root.outputIcon()
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.display

                HeroGlyphProbe { id: glyphProbeHigh; text: "\uf028" }
                HeroGlyphProbe { id: glyphProbeMid; text: "\uf027" }
                HeroGlyphProbe { id: glyphProbeLow; text: "\uf026" }
                HeroGlyphProbe { id: glyphProbeMuted; text: "\ueee8" }
                HeroGlyphProbe { id: glyphProbePhones; text: "\udb80\udecb" }
              }
            }

            // Compact on/off switch on the trailing edge of the hero, and the
            // header's only cursor target. Checked means something is still
            // audible, so muting everything reads as switching audio off.
            trailingControl: Component {
              ToggleSwitch {
                id: powerSwitch
                checked: root.anyAudible
                hasCursor: root.headerHasCursor
                foreground: root.bar.foreground
                onHovered: function(on) { if (on) root.setHeaderCursor() }
                onToggled: root.toggleAllMuted()

                PanelToolTip {
                  visible: powerSwitch.containsMouse
                  text: root.toggleHint
                  fontFamily: root.bar.fontFamily
                }
              }
            }
          }

          // ---- Output devices ----
          PanelSeparator {
            foreground: root.bar.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(6)

            // Rows slide to their new slot when the list reorders (default
            // device hoist) or a neighbour is inserted/removed.
            move: rowMotion1.move

            RowMotion { id: rowMotion1 }

            Item {
              width: parent.width
              implicitHeight: Math.max(outputHeader.implicitHeight, outputPercent.implicitHeight)

              PanelSectionHeader {
                id: outputHeader
                text: "OUTPUT"
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: outputPercent
                text: Math.round(((outputSliderRow.sliderItem && outputSliderRow.sliderItem.dragging
                                   ? outputSliderRow.sliderItem.liveValue : root.outputVolume)) * 100) + "%"
                color: Style.tertiaryText(root.bar.foreground)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.outputMuted ? 0.5 : 1.0
              }
            }

            SliderRow {
              // Hover moves the cursor here, so the cursor alone paints: no second
              // lit row after the keyboard takes over.
              hoverPaints: false
              id: outputSliderRow

              width: parent.width
              enabled: !!root.sink
              hasCursor: root.cursorActive && root.focusSection === "output" && root.selectedIndex === -1
              onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(outputSliderRow)
              onHoveredChanged: {
                if (hovered) {
                  root.cursorActive = true
                  root.focusSection = "output"
                  root.selectedIndex = -1
                }
              }

              slider: PanelSlider {
                id: outputSlider

                anchors.fill: parent
                bar: root.bar
                minimum: 0
                maximum: 1
                step: 0.05
                value: root.outputVolume
                sliderOpacity: root.outputMuted ? 0.5 : 1.0
                onMoved: function(v) { root.setOutputVolume(v) }
                onRightClicked: root.toggleOutputMute()
              }
            }

            Repeater {
              // Keyed by node id and diff-synced (refreshDisplayAudioModels),
              // so a list change moves/inserts/removes rows instead of
              // rebuilding every delegate.
              model: sinkRowModel

              // Wrapper opens the active-to-rest gap: the default sink is
              // hoisted to index 0, so the row after it grows to make that
              // gap read as Style.space(8) total (the Column spacing already
              // contributes space(6)). Only while the leader is the default.
              delegate: Item {
                id: sinkSlot
                required property var node
                required property int index
                readonly property bool afterActiveLeader: index === 1 && !!(root.sink && root.displayAudioSinks[0] && root.displayAudioSinks[0].id === root.sink.id)

                width: panelColumn.width
                height: sinkRowItem.implicitHeight + (afterActiveLeader ? Style.space(8) - Style.space(6) : 0)

                SinkRow {
                  id: sinkRowItem
                  width: parent.width
                  anchors.bottom: parent.bottom
                  node: sinkSlot.node
                  rowIndex: sinkSlot.index
                }
              }
            }
          }

          // ---- Input ----
          PanelSeparator {
            visible: root.displayAudioSources.length > 0 || !!root.source
            foreground: root.bar.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.displayAudioSources.length > 0 || !!root.source

            // Rows slide to their new slot when the list reorders (default
            // device hoist) or a neighbour is inserted/removed.
            move: rowMotion2.move

            RowMotion { id: rowMotion2 }

            Item {
              width: parent.width
              implicitHeight: Math.max(microphoneHeader.implicitHeight, microphonePercent.implicitHeight)

              PanelSectionHeader {
                id: microphoneHeader
                text: "INPUT"
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: microphonePercent
                text: Math.round(((inputSliderRow.sliderItem && inputSliderRow.sliderItem.dragging
                                   ? inputSliderRow.sliderItem.liveValue : root.inputVolume)) * 100) + "%"
                color: Style.tertiaryText(root.bar.foreground)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.inputMuted ? 0.5 : 1.0
              }
            }

            SliderRow {
              // Hover moves the cursor here, so the cursor alone paints: no second
              // lit row after the keyboard takes over.
              hoverPaints: false
              id: inputSliderRow

              visible: !!root.source
              width: parent.width
              enabled: !!root.source
              contentPosition: "below"
              contentSpacing: Style.space(5)
              hasCursor: root.cursorActive && root.focusSection === "input" && root.selectedIndex === -1
              onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(inputSliderRow)
              onHoveredChanged: {
                if (hovered) {
                  root.cursorActive = true
                  root.focusSection = "input"
                  root.selectedIndex = -1
                }
              }

              slider: PanelSlider {
                id: inputSlider

                anchors.fill: parent
                bar: root.bar
                minimum: 0
                maximum: 1
                step: 0.05
                value: root.inputVolume
                sliderOpacity: root.inputMuted ? 0.5 : 1.0
                onMoved: function(v) { root.setInputVolume(v) }
                onRightClicked: root.toggleInputMute()
              }

              // The mic's own level, under the volume it is being captured
              // at. `live` gives it the audio attack/release and the
              // peak-hold mark; the meter owns its own smoothing, so there
              // is no Behavior here.
              content: LevelMeter {
                width: parent.width
                live: true
                value: inputPeakMonitor.peak
                foreground: root.bar.foreground
                opacity: root.inputMuted ? 0.35 : 1.0
              }
            }

            Repeater {
              model: sourceRowModel

              // Same wrapper shape as the sink list: active input leads, and
              // the following row opens the gap to Style.space(8) total.
              delegate: Item {
                id: sourceSlot
                required property var node
                required property int index
                readonly property bool afterActiveLeader: index === 1 && !!(root.source && root.displayAudioSources[0] && root.displayAudioSources[0].id === root.source.id)

                width: panelColumn.width
                height: sourceRowItem.implicitHeight + (afterActiveLeader ? Style.space(8) - Style.space(6) : 0)

                SourceRow {
                  id: sourceRowItem
                  width: parent.width
                  anchors.bottom: parent.bottom
                  node: sourceSlot.node
                  rowIndex: sourceSlot.index
                }
              }
            }
          }

          // ---- Per-app streams ----
          PanelSeparator {
            visible: root.displayAudioStreams.length > 0
            foreground: root.bar.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.displayAudioStreams.length > 0

            // Rows slide to their new slot when the list reorders (default
            // device hoist) or a neighbour is inserted/removed.
            move: rowMotion3.move

            RowMotion { id: rowMotion3 }

            PanelSectionHeader {
              text: "SOURCES"
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
            }

            Repeater {
              model: streamRowModel

              StreamRow {
                required property int index
                width: panelColumn.width
                rowIndex: index
              }
            }
          }
        }
      }
    }
  }

  // ---- Reusable inline components ----

  // Invisible measuring copy of the hero speaker icon (see hero iconComponent).
  component HeroGlyphProbe: Text {
    visible: false
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.display
  }

  // Output device row — cursor target inside the "output" section. Mouse
  // hover updates the panel cursor at the root; visuals come entirely
  // from hasCursor/current via ListItem, never from containsMouse.
  component SinkRow: ListItem {
    id: sinkRow
    required property var node
    required property int rowIndex

    readonly property bool isActive: root.sink && node && root.sink.id === node.id
    hasCursor: root.rowHasCursor("output", node)
    onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(sinkRow)
    current: isActive
    foreground: root.bar.foreground
    implicitHeight: Math.max(sinkIcon.implicitHeight, sinkLabel.implicitHeight) + Style.spacing.xl

    icon: Text {
      id: sinkIcon
      anchors.centerIn: parent
      text: root.sinkGlyph(sinkRow.node)
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.title
    }

    content: Text {
      id: sinkLabel
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width
      text: root.nodeLabel(sinkRow.node)
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: sinkRow.isActive
      elide: Text.ElideRight
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onContainsMouseChanged: if (containsMouse) {
        root.cursorActive = true
        root.focusSection = "output"
        root.selectedIndex = sinkRow.rowIndex
      }
      onClicked: root.setDefaultSink(sinkRow.node)
    }
  }

  // Input device row — the same ListItem structure and selection treatment
  // as output devices, scoped to the panel's "input" cursor section.
  component SourceRow: ListItem {
    id: sourceRow
    required property var node
    required property int rowIndex

    readonly property bool isActive: root.source && node && root.source.id === node.id
    hasCursor: root.rowHasCursor("input", node)
    onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(sourceRow)
    current: isActive
    foreground: root.bar.foreground
    implicitHeight: Math.max(sourceIcon.implicitHeight, sourceLabel.implicitHeight) + Style.spacing.xl

    icon: Text {
      id: sourceIcon
      anchors.centerIn: parent
      text: root.sourceGlyph(sourceRow.node)
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.title
    }

    content: Text {
      id: sourceLabel
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width
      text: root.nodeLabel(sourceRow.node)
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      font.bold: sourceRow.isActive
      elide: Text.ElideRight
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onContainsMouseChanged: if (containsMouse) {
        root.cursorActive = true
        root.focusSection = "input"
        root.selectedIndex = sourceRow.rowIndex
      }
      onClicked: root.setDefaultSource(sourceRow.node)
    }
  }

  // Per-app stream slider — cursor target inside the "streams" section.
  // The row composes the stream metadata above the slider. h/l adjusts THIS
  // stream's volume when the cursor sits here; Enter/Space mutes it.
  component StreamRow: SliderRow {
    // Hover moves the cursor here, so the cursor alone paints: no second
    // lit row after the keyboard takes over.
    hoverPaints: false
    id: streamRow
    required property var node
    required property int rowIndex

    readonly property real streamVolume: node && node.audio ? node.audio.volume : 0
    readonly property bool streamMuted: node && node.audio ? node.audio.muted : false
    readonly property bool isActive: root.streamRepresentsPlayer(node, root.activeMediaPlayer)

    contentPosition: "above"
    contentSpacing: Style.space(2)
    hasCursor: root.rowHasCursor("streams", node)
    onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(streamRow)
    onHoveredChanged: {
      if (hovered) {
        root.cursorActive = true
        root.focusSection = "streams"
        root.selectedIndex = streamRow.rowIndex
      }
    }

    content: Item {
      id: streamHeader

      width: parent.width
      implicitHeight: Math.max(streamMuteIcon.implicitHeight, streamLabel.implicitHeight, streamPct.implicitHeight)

      Text {
        id: streamMuteIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(24)
        horizontalAlignment: Text.AlignHCenter
        text: streamRow.streamMuted ? "󰝟" : "󰕾"
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.title
        opacity: streamRow.streamMuted ? 0.5 : 1.0

        MouseArea {
          anchors.centerIn: parent
          width: Style.space(22)
          height: parent.height
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (streamRow.node && streamRow.node.audio)
              streamRow.node.audio.muted = !streamRow.node.audio.muted
          }
        }
      }

      Text {
        id: streamPct
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(36)
        horizontalAlignment: Text.AlignRight
        text: Math.round(streamRow.streamVolume * 100) + "%"
        color: Style.tertiaryText(root.bar.foreground)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        opacity: streamRow.streamMuted ? 0.5 : 1.0
      }

      Text {
        id: streamLabel
        anchors.left: streamMuteIcon.right
        anchors.leftMargin: Style.space(8)
        anchors.right: streamPct.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: root.streamLabel(streamRow.node)
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: streamRow.isActive
        elide: Text.ElideRight
      }
    }

    slider: PanelSlider {
      anchors.fill: parent
      bar: root.bar
      minimum: 0
      maximum: 1.5
      step: 0.05
      value: streamVolume
      sliderOpacity: streamMuted ? 0.5 : 1.0
      onMoved: function(v) {
        if (streamRow.node && streamRow.node.audio) streamRow.node.audio.volume = v
      }
      onRightClicked: {
        if (streamRow.node && streamRow.node.audio)
          streamRow.node.audio.muted = !streamRow.node.audio.muted
      }
    }
  }
}
