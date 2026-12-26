import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Productive Pomodoro Workspace
//
// A ready-to-go Pomodoro timer on the bar:
//   - Bar: purpose label + MM:SS timer. Click opens the popup; scroll on the
//     bar changes time by 1 minute per notch and plays a mechanical tick.
//   - Popup: Timer and Settings tabs. Purpose heading and editable purpose
//     sit on top, the countdown and optional progress ring below.
//   - Phase changes notify and switch automatically (work -> break, after
//     every Nth work session -> long break, break -> work), paused and ready.
//   - Runtime state and settings persist in this widget's shell.json entry.
BarWidget {
  id: root
  moduleName: "farid.productive-pomodoro"

  readonly property string ipcTarget: "farid.productive-pomodoro"
  readonly property int minSeconds: 60
  readonly property int maxSeconds: 120 * 60

  // ---------------------------------------------------------------- settings
  readonly property int workMinutes: clampInt(setting("workMinutes", 25), 1, 120, 25)
  readonly property int breakMinutes: clampInt(setting("breakMinutes", 5), 1, 120, 5)
  readonly property int longBreakMinutes: clampInt(setting("longBreakMinutes", 15), 1, 120, 15)
  readonly property int longBreakInterval: clampInt(setting("longBreakInterval", 4), 1, 12, 4)
  readonly property string countdownStyle: normalizeStyle(setting("countdownStyle", "plain"))
  readonly property bool showRing: toBool(setting("showRing", true), true)
  readonly property bool tickSound: toBool(setting("tickSound", true), true)

  // ----------------------------------------------------------- runtime state
  // These bindings pick up persisted values when the bar injects `settings`;
  // assigning a new value below breaks the binding as usual.
  property string phase: normalizePhase(setting("statePhase", "work"))
  property int remainingSeconds: clampInt(setting("stateRemaining", defaultRemainingSeconds()), 0, maxSeconds, defaultRemainingSeconds())
  property bool running: toBool(setting("stateRunning", false), false)
  property double deadlineMs: Number(setting("stateDeadline", 0)) || 0
  property int completedWorkSessions: clampInt(setting("stateCompleted", 0), 0, 9999, 0)
  // Whether the current phase has been started or moved away from its
  // untouched default. Only an untouched phase lets scroll also edit the
  // phase's configured duration. Kept as plain state (not derived) so a
  // transient mismatch while updating remaining + settings together cannot
  // flip it.
  property bool phaseTouched: toBool(setting("stateTouched", false), false)
  readonly property bool touchedNow: phaseTouched || running || remainingSeconds !== phaseDefaultSeconds
  property string purposeText: sanitizePurpose(setting("purposeText", strings.t("presetStudying"))) || strings.t("presetStudying")

  // Runtime UI state.
  property bool popupOpen: false
  property string popupTab: "timer"
  property real wheelAccumulator: 0

  // Derived.
  readonly property int phaseDefaultSeconds: phaseDurationSeconds(phase)
  readonly property bool atDefault: remainingSeconds === phaseDefaultSeconds
  readonly property string displayTime: formatTime(remainingSeconds)
  readonly property string phaseLabel: phase === "work" ? purposeText
    : (phase === "break" ? strings.t("phaseBreak") : strings.t("phaseLongBreak"))
  readonly property string barLabel: elide(phaseLabel, 14)
  readonly property string statusLabel: running ? strings.t("running")
    : (atDefault && !touchedNow ? strings.t("ready") : strings.t("paused"))
  readonly property string styleName: styleLabel(countdownStyle)
  readonly property bool opened: popupOpen

  // Popup geometry / palette.
  readonly property real popupTimerFont: Math.round(Style.font.displayLarge * 1.5)
  readonly property real ringSize: Math.max(196, Math.round(popupTimerFont * 4.5))
  readonly property color popupFg: Commons.Color.popups.text
  readonly property color popupMuted: Qt.rgba(popupFg.r, popupFg.g, popupFg.b, 0.62)
  readonly property color popupAccent: Commons.Color.accent
  readonly property color dividerColor: Qt.rgba(popupFg.r, popupFg.g, popupFg.b, 0.12)

  readonly property var presetKeys: ["presetStudying", "presetResearch", "presetCoding", "presetBreak"]
  readonly property var styleChoices: [
    { value: "plain", labelKey: "stylePlain" },
    { value: "slide", labelKey: "styleSlide" },
    { value: "odometer", labelKey: "styleOdometer" },
    { value: "flip", labelKey: "styleFlip" }
  ]

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // ---------------------------------------------------------------- helpers
  function toBool(v, fallback) {
    if (v === true || v === false) return v
    if (v === "true") return true
    if (v === "false") return false
    return fallback
  }

  function clampInt(v, minV, maxV, fallback) {
    var n = parseInt(v, 10)
    if (!isFinite(n)) n = fallback
    return Math.max(minV, Math.min(maxV, n))
  }

  function normalizePhase(v) {
    var s = String(v || "")
    return (s === "work" || s === "break" || s === "longBreak") ? s : "work"
  }

  function normalizeStyle(v) {
    var s = String(v || "")
    return (s === "plain" || s === "slide" || s === "odometer" || s === "flip") ? s : "plain"
  }

  function sanitizePurpose(text) {
    var s = String(text === undefined || text === null ? "" : text)
    s = s.replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim()
    return s.slice(0, 48)
  }

  function phaseDurationSeconds(p) {
    if (p === "work") return root.workMinutes * 60
    if (p === "break") return root.breakMinutes * 60
    return root.longBreakMinutes * 60
  }

  function defaultRemainingSeconds() {
    return phaseDurationSeconds(root.phase)
  }

  function formatTime(total) {
    var s = Math.max(0, Math.floor(total))
    var m = Math.floor(s / 60)
    var sec = s % 60
    return String(m).padStart(2, "0") + ":" + String(sec).padStart(2, "0")
  }

  function elide(text, maxLen) {
    var t = String(text || "")
    return t.length <= maxLen ? t : (t.slice(0, Math.max(1, maxLen - 1)) + "…")
  }

  function styleLabel(style) {
    if (style === "slide") return strings.t("styleSlide")
    if (style === "odometer") return strings.t("styleOdometer")
    if (style === "flip") return strings.t("styleFlip")
    return strings.t("stylePlain")
  }

  // ------------------------------------------------------------ persistence
  function saveSettingsEntry(patch) {
    var entry = { id: root.moduleName }
    for (var key in root.settings) if (key !== "id") entry[key] = root.settings[key]
    for (var k in patch) entry[k] = patch[k]
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function runtimePatch() {
    return {
      statePhase: root.phase,
      stateRemaining: root.remainingSeconds,
      stateRunning: root.running,
      stateDeadline: root.deadlineMs,
      stateCompleted: root.completedWorkSessions,
      stateTouched: root.phaseTouched,
      purposeText: root.purposeText
    }
  }

  function persistWith(extra) {
    var patch = runtimePatch()
    if (extra) for (var k in extra) patch[k] = extra[k]
    saveSettingsEntry(patch)
  }

  function persistState() {
    persistWith(null)
  }

  // ------------------------------------------------------------- countdown
  function startPause() {
    if (root.running) {
      var left = 0
      if (root.deadlineMs > 0)
        left = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000))
      else
        left = root.remainingSeconds
      root.running = false
      root.deadlineMs = 0
      if (left <= 0) {
        root.remainingSeconds = 0
        root.advancePhase(false)
        return
      }
      root.remainingSeconds = left
      root.persistState()
      return
    }
    if (root.remainingSeconds <= 0) {
      root.remainingSeconds = root.phaseDefaultSeconds
      root.phaseTouched = false
    }
    root.phaseTouched = true
    root.deadlineMs = Date.now() + root.remainingSeconds * 1000
    root.running = true
    root.persistState()
  }

  function resetPhase() {
    root.running = false
    root.deadlineMs = 0
    root.remainingSeconds = root.phaseDefaultSeconds
    root.phaseTouched = false
    root.persistState()
  }

  function skipPhase() {
    root.advancePhase(true)
  }

  function tick() {
    if (!root.running) return
    var now = Date.now()
    if (!root.deadlineMs || root.deadlineMs <= 0)
      root.deadlineMs = now + root.remainingSeconds * 1000
    var left = Math.ceil((root.deadlineMs - now) / 1000)
    if (left <= 0) {
      root.remainingSeconds = 0
      root.advancePhase(false)
      return
    }
    if (left !== root.remainingSeconds) root.remainingSeconds = left
  }

  function advancePhase(fromSkip) {
    var finished = root.phase
    var nextPhase = "work"
    var isLong = false
    root.running = false
    root.deadlineMs = 0

    if (finished === "work") {
      if (fromSkip) {
        // Skipping a work session does not complete it, so it neither counts
        // toward the long-break interval nor triggers a notification.
        nextPhase = "break"
      } else {
        root.completedWorkSessions = root.completedWorkSessions + 1
        isLong = (root.completedWorkSessions % root.longBreakInterval) === 0
        nextPhase = isLong ? "longBreak" : "break"
      }
    }

    root.phase = nextPhase
    root.remainingSeconds = phaseDurationSeconds(nextPhase)
    root.phaseTouched = false

    if (!fromSkip) {
      if (finished === "work") {
        root.notify(
          isLong ? strings.t("notifyLongBreakTitle") : strings.t("notifyBreakTitle"),
          (isLong ? strings.t("notifyLongBreakBody") : strings.t("notifyBreakBody")).arg(root.purposeText)
        )
      } else {
        root.notify(
          strings.t("notifyBackTitle"),
          strings.t("notifyBackBody").arg(root.purposeText)
        )
      }
    }
    root.persistState()
  }

  function notify(title, body) {
    notifyProc.command = ["omarchy-notification-send", "--app-name", "Productive Pomodoro", "-u", "normal", String(title), String(body)]
    notifyProc.running = true
  }

  function playTick() {
    if (!root.tickSound || tickProc.running) return
    var path = String(Qt.resolvedUrl("tick.wav")).replace(/^file:\/\//, "")
    try {
      path = decodeURIComponent(path)
    } catch (e) {
    }
    tickProc.command = [
      "sh", "-c",
      "if command -v pw-play >/dev/null 2>&1; then pw-play --volume=0.55 \"$1\" >/dev/null 2>&1; elif command -v paplay >/dev/null 2>&1; then paplay \"$1\" >/dev/null 2>&1; fi",
      "sh", path
    ]
    tickProc.running = true
  }

  // Scroll-on-bar adjustment: one minute per notch. A running timer pauses
  // first and keeps the elapsed part of its current second. When the phase is
  // untouched at its default, the phase's configured duration moves too.
  function adjustByMinutes(step) {
    if (!step) return
    var wasRunning = root.running
    var precise = root.remainingSeconds
    if (wasRunning && root.deadlineMs > 0)
      precise = Math.max(0, Math.ceil((root.deadlineMs - Date.now()) / 1000))
    var untouchedDefault = !wasRunning && !root.touchedNow && root.remainingSeconds === root.phaseDefaultSeconds
    var next = Math.max(root.minSeconds, Math.min(root.maxSeconds, precise + step * 60))
    var changed = next !== precise
    if (!changed && !wasRunning) return

    var patch = {}
    if (wasRunning) {
      // Scrolling pauses a running timer, keeping its elapsed portion.
      root.running = false
      root.deadlineMs = 0
      root.phaseTouched = true
      root.remainingSeconds = precise
    }
    if (changed) {
      if (untouchedDefault) {
        var mins = Math.round(next / 60)
        if (root.phase === "work") patch.workMinutes = mins
        else if (root.phase === "break") patch.breakMinutes = mins
        else patch.longBreakMinutes = mins
      }
      root.remainingSeconds = next
    }
    root.persistWith(patch)
    if (changed) root.playTick()
  }

  function handleWheel(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return
    root.adjustByMinutes(wheel.steps > 0 ? 1 : -1)
  }

  // -------------------------------------------------------------- popup API
  function open() {
    root.popupTab = "timer"
    root.popupOpen = true
  }

  function close() {
    if (!root.popupOpen) return
    // Commit any edit still sitting in the purpose field.
    if (purposeField && purposeField.text !== undefined) root.setPurpose(purposeField.text)
    root.popupOpen = false
  }

  function togglePopup() {
    if (root.popupOpen) root.close()
    else root.open()
  }

  function setPurpose(text) {
    var t = sanitizePurpose(text)
    if (t === "") t = root.purposeText || strings.t("presetStudying")
    if (purposeField) purposeField.text = t
    if (t === root.purposeText) return
    root.purposeText = t
    root.persistState()
  }

  function setCountdownStyle(value) {
    var s = normalizeStyle(value)
    if (s === root.countdownStyle) return
    root.persistWith({ countdownStyle: s })
  }

  function setDuration(key, value) {
    var isInterval = key === "longBreakInterval"
    var fallback = isInterval ? root.longBreakInterval
      : (key === "workMinutes" ? root.workMinutes : (key === "breakMinutes" ? root.breakMinutes : root.longBreakMinutes))
    var v = clampInt(value, 1, isInterval ? 12 : 120, fallback)
    var previous = isInterval ? root.longBreakInterval
      : (key === "workMinutes" ? root.workMinutes : (key === "breakMinutes" ? root.breakMinutes : root.longBreakMinutes))
    if (v === previous) return

    var oldDefault = root.phaseDefaultSeconds
    var affectsPhase = (key === "workMinutes" && root.phase === "work")
      || (key === "breakMinutes" && root.phase === "break")
      || (key === "longBreakMinutes" && root.phase === "longBreak")
    if (affectsPhase && !root.running && !root.touchedNow && root.remainingSeconds === oldDefault)
      root.remainingSeconds = v * 60

    var patch = {}
    patch[key] = v
    root.persistWith(patch)
  }

  function setShowRing(value) {
    if (root.showRing === value) return
    root.persistWith({ showRing: value })
  }

  function setTickSound(value) {
    if (root.tickSound === value) return
    root.persistWith({ tickSound: value })
  }

  // IPC peer entry points (broadcast() calls these on every bar instance).
  function ipcToggle() { root.startPause() }
  function ipcReset() { root.resetPhase() }
  function ipcSkip() { root.skipPhase() }
  function ipcAddMinute() { root.adjustByMinutes(1) }
  function ipcSubMinute() { root.adjustByMinutes(-1) }

  ShellIpc {
    target: root.ipcTarget

    function toggle(): void { root.broadcast("ipcToggle") }
    function reset(): void { root.broadcast("ipcReset") }
    function skip(): void { root.broadcast("ipcSkip") }
    function addMinute(): void { root.broadcast("ipcAddMinute") }
    function subMinute(): void { root.broadcast("ipcSubMinute") }
    function open(): void { root.open() }
    function openSettings(): void { root.open(); root.popupTab = "settings" }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function togglePanel(): void { root.togglePopup() }
  }

  Component.onCompleted: if (root.running) root.tick()

  // ---------------------------------------------------------------- runtime
  Timer {
    id: ticker
    interval: 250
    repeat: true
    running: root.running
    onTriggered: root.tick()
  }

  Process { id: notifyProc }
  Process { id: tickProc }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // -------------------------------------------------------------------- bar
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    labelVisible: false
    hasVisualContent: true
    fixedWidth: barRow.implicitWidth + Math.round(Style.spaceReal(10) * 2)
    tooltipText: root.phaseLabel + " · " + root.displayTime + " · " + root.statusLabel
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.togglePopup()
    }
    onWheelMoved: function(delta) { root.handleWheel(delta) }

    Row {
      id: barRow
      anchors.centerIn: parent
      spacing: Style.space(5)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.barLabel
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }

      TimerDisplay {
        anchors.verticalCenter: parent.verticalCenter
        text: root.displayTime
        style: root.countdownStyle
        color: button.foreground
        fontFamily: button.fontFamily
        fontSize: button.fontSize
        bold: true
      }
    }
  }

  // ------------------------------------------------------------------ popup
  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(popupContent.implicitHeight)

    ColumnLayout {
      id: popupContent
      anchors.fill: parent
      spacing: Style.spacing.lg

      // Tabs
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.spacing.lg

        Button {
          Layout.fillWidth: true
          text: strings.t("tabTimer")
          iconText: "󱎫"
          selected: root.popupTab === "timer"
          bordered: true
          foreground: root.popupFg
          accent: root.popupAccent
          fontFamily: Style.font.family
          onClicked: root.popupTab = "timer"
        }

        Button {
          Layout.fillWidth: true
          text: strings.t("tabSettings")
          iconText: "󰒓"
          selected: root.popupTab === "settings"
          bordered: true
          foreground: root.popupFg
          accent: root.popupAccent
          fontFamily: Style.font.family
          onClicked: root.popupTab = "settings"
        }
      }

      // ------------------------------------------------------------- Timer tab
      ColumnLayout {
        visible: root.popupTab === "timer"
        Layout.fillWidth: true
        spacing: Style.spacing.lg

        // Purpose heading on top, limited to the timer's width below.
        Text {
          id: phaseHeading
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: root.ringSize
          Layout.maximumWidth: root.ringSize
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.phaseLabel
          color: root.popupFg
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          font.bold: true
          elide: Text.ElideRight
        }

        // Purpose text field
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.xs

          Text {
            textFormat: Text.PlainText
            text: strings.t("purposeLabel")
            color: root.popupMuted
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          TextField {
            id: purposeField
            Layout.fillWidth: true
            text: root.purposeText
            placeholderText: strings.t("purposePlaceholder")
            maximumLength: 48
            foreground: root.popupFg
            accent: root.popupAccent
            font.family: Style.font.family
            onEditingFinished: root.setPurpose(text)
            onAccepted: {
              root.setPurpose(text)
              focus = false
            }
          }
        }

        // Quick presets
        Flow {
          Layout.fillWidth: true
          spacing: Style.spacing.sm

          Repeater {
            model: root.presetKeys
            delegate: Button {
              required property string modelData
              text: strings.t(modelData)
              bordered: true
              foreground: root.popupFg
              accent: root.popupAccent
              fontFamily: Style.font.family
              horizontalPadding: Style.spacing.lg
              verticalPadding: Style.spacing.sm
              onClicked: root.setPurpose(strings.t(modelData))
            }
          }
        }

        // Countdown circle + MM:SS
        Item {
          id: clockArea
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: root.ringSize
          Layout.preferredHeight: root.ringSize

          Canvas {
            id: ringCanvas
            anchors.fill: parent
            visible: root.showRing
            antialiasing: true

            readonly property color accentColor: root.popupAccent
            readonly property color trackColor: Qt.rgba(root.popupFg.r, root.popupFg.g, root.popupFg.b, 0.14)
            onAccentColorChanged: requestPaint()
            onTrackColorChanged: requestPaint()

            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              var stroke = Math.max(5, Math.round(Style.space(7)))
              var cx = width / 2
              var cy = height / 2
              var radius = Math.max(1, Math.min(width, height) / 2 - stroke / 2 - 1)
              ctx.lineCap = "round"
              ctx.lineWidth = stroke

              ctx.strokeStyle = trackColor
              ctx.beginPath()
              ctx.arc(cx, cy, radius, 0, Math.PI * 2)
              ctx.stroke()

              var total = Math.max(1, root.phaseDefaultSeconds)
              var frac = Math.max(0, Math.min(1, root.remainingSeconds / total))
              if (frac > 0.0005) {
                ctx.strokeStyle = accentColor
                ctx.beginPath()
                ctx.arc(cx, cy, radius, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac, false)
                ctx.stroke()
              }
            }
          }

          Connections {
            target: root
            function onRemainingSecondsChanged() { if (ringCanvas.visible) ringCanvas.requestPaint() }
            function onPhaseChanged() { if (ringCanvas.visible) ringCanvas.requestPaint() }
            function onPhaseDefaultSecondsChanged() { if (ringCanvas.visible) ringCanvas.requestPaint() }
            function onShowRingChanged() { if (ringCanvas.visible) ringCanvas.requestPaint() }
            function onPopupOpenChanged() { if (root.popupOpen) ringCanvas.requestPaint() }
          }

          TimerDisplay {
            id: popupTimer
            anchors.centerIn: parent
            text: root.displayTime
            style: root.countdownStyle
            color: root.popupFg
            fontFamily: Style.font.family
            fontSize: root.popupTimerFont
            bold: true
          }

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: popupTimer.bottom
            anchors.topMargin: Style.space(7)
            textFormat: Text.PlainText
            text: root.statusLabel
            color: root.popupMuted
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        // Controls
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.lg

          Button {
            Layout.fillWidth: true
            text: root.running ? strings.t("pause") : strings.t("start")
            iconText: root.running ? "󰏤" : "󰐊"
            selected: true
            bordered: true
            foreground: root.popupFg
            accent: root.popupAccent
            fontFamily: Style.font.family
            fontSize: Style.font.subtitle
            verticalPadding: Style.spacing.xl
            onClicked: root.startPause()
          }

          Button {
            text: strings.t("reset")
            iconText: "󰜉"
            bordered: true
            foreground: root.popupFg
            accent: root.popupAccent
            fontFamily: Style.font.family
            verticalPadding: Style.spacing.xl
            onClicked: root.resetPhase()
          }

          Button {
            text: strings.t("skip")
            iconText: "󰒭"
            bordered: true
            foreground: root.popupFg
            accent: root.popupAccent
            fontFamily: Style.font.family
            verticalPadding: Style.spacing.xl
            onClicked: root.skipPhase()
          }
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: strings.t("scrollHint")
          color: root.popupMuted
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }

      // ---------------------------------------------------------- Settings tab
      ColumnLayout {
        visible: root.popupTab === "settings"
        Layout.fillWidth: true
        spacing: Style.spacing.lg

        Text {
          textFormat: Text.PlainText
          text: strings.t("durationsHeading")
          color: root.popupFg
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        GridLayout {
          Layout.fillWidth: true
          columns: 2
          columnSpacing: Style.spacing.xxl
          rowSpacing: Style.spacing.xl

          NumberField {
            id: workField
            label: strings.t("workMinutes")
            from: 1
            to: 120
            value: root.workMinutes
            fieldWidth: Style.space(116)
            foreground: root.popupFg
            accent: root.popupAccent
            onModified: function(value) { root.setDuration("workMinutes", value) }
          }

          NumberField {
            id: breakField
            label: strings.t("breakMinutes")
            from: 1
            to: 120
            value: root.breakMinutes
            fieldWidth: Style.space(116)
            foreground: root.popupFg
            accent: root.popupAccent
            onModified: function(value) { root.setDuration("breakMinutes", value) }
          }

          NumberField {
            id: longBreakField
            label: strings.t("longBreakMinutes")
            from: 1
            to: 120
            value: root.longBreakMinutes
            fieldWidth: Style.space(116)
            foreground: root.popupFg
            accent: root.popupAccent
            onModified: function(value) { root.setDuration("longBreakMinutes", value) }
          }

          NumberField {
            id: intervalField
            label: strings.t("longBreakInterval")
            from: 1
            to: 12
            value: root.longBreakInterval
            fieldWidth: Style.space(116)
            foreground: root.popupFg
            accent: root.popupAccent
            onModified: function(value) { root.setDuration("longBreakInterval", value) }
          }
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 1
          color: root.dividerColor
        }

        Text {
          textFormat: Text.PlainText
          text: strings.t("styleHeading")
          color: root.popupFg
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.spacing.sm

          Repeater {
            model: root.styleChoices
            delegate: Button {
              required property var modelData
              text: strings.t(modelData.labelKey)
              selected: root.countdownStyle === modelData.value
              bordered: true
              foreground: root.popupFg
              accent: root.popupAccent
              fontFamily: Style.font.family
              verticalPadding: Style.spacing.lg
              onClicked: root.setCountdownStyle(modelData.value)
            }
          }
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 1
          color: root.dividerColor
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.lg

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: strings.t("showRing")
            color: root.popupFg
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          ToggleSwitch {
            checked: root.showRing
            foreground: root.popupFg
            accent: root.popupAccent
            onToggled: root.setShowRing(!root.showRing)
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.lg

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: strings.t("tickSound")
            color: root.popupFg
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          ToggleSwitch {
            checked: root.tickSound
            foreground: root.popupFg
            accent: root.popupAccent
            onToggled: root.setTickSound(!root.tickSound)
          }
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: strings.t("settingsHint")
          color: root.popupMuted
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }
    }
  }

  // A user edit inside QQC.SpinBox assigns its own value property, which
  // detaches NumberField's internal binding. Keep each spin box tracking its
  // setting anyway, so scroll-on-bar and external changes are reflected in the
  // Settings tab too.
  Binding { target: workField.field; property: "value"; value: root.workMinutes }
  Binding { target: breakField.field; property: "value"; value: root.breakMinutes }
  Binding { target: longBreakField.field; property: "value"; value: root.longBreakMinutes }
  Binding { target: intervalField.field; property: "value"; value: root.longBreakInterval }
}
