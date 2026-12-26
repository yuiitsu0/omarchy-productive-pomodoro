import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

// Animated MM:SS countdown digits.
// Styles:
//   plain     - static text, no per-character animation (default)
//   slide     - outgoing digit slides up and fades, incoming slides in
//   odometer  - each digit sits on a vertical reel that rolls one step
//   flip      - each digit card folds vertically like a split-flap display
Item {
  id: root

  property string text: "25:00"
  property string style: "plain"
  property color color: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.body
  property bool bold: true
  property real flipPadding: Math.max(2, Math.round(fontSize * 0.12))

  readonly property bool animatedStyle: style === "slide" || style === "odometer" || style === "flip"
  readonly property string normalizedText: text.length > 0 ? text : "00:00"
  readonly property var cells: normalizedText.split("")
  readonly property int cellHeight: Math.ceil(metrics.height)

  Text {
    id: measure
    visible: false
    text: "0"
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    font.bold: root.bold
  }

  FontMetrics {
    id: metrics
    font: measure.font
  }

  implicitWidth: root.animatedStyle ? row.implicitWidth : plainText.implicitWidth
  implicitHeight: root.animatedStyle ? root.cellHeight : plainText.implicitHeight

  Text {
    id: plainText
    visible: !root.animatedStyle
    textFormat: Text.PlainText
    text: root.normalizedText
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    font.bold: root.bold
  }

  Row {
    id: row
    visible: root.animatedStyle
    anchors.verticalCenter: parent.verticalCenter
    spacing: 0

    Repeater {
      model: root.cells
      delegate: Item {
        id: cell
        required property string modelData
        required property int index

        readonly property bool isDigit: modelData >= "0" && modelData <= "9"
        readonly property real advance: metrics.advanceWidth(modelData)
        readonly property real flipPad: root.style === "flip" && isDigit ? root.flipPadding : 0

        implicitWidth: Math.ceil(advance + flipPad * 2) + (isDigit ? 1 : 0)
        implicitHeight: root.cellHeight

        Text {
          visible: !cell.isDigit
          textFormat: Text.PlainText
          text: cell.modelData
          color: root.color
          font.family: root.fontFamily
          font.pixelSize: root.fontSize
          font.bold: root.bold
          anchors.centerIn: parent
        }

        Loader {
          id: slotLoader
          anchors.fill: parent
          active: cell.isDigit
          sourceComponent: root.style === "slide" ? slideSlot : (root.style === "odometer" ? odometerSlot : flipSlot)
        }

        Binding {
          target: slotLoader.item
          property: "targetChar"
          value: cell.modelData
          when: slotLoader.item !== null
        }
        Binding {
          target: slotLoader.item
          property: "slotWidth"
          value: cell.width
          when: slotLoader.item !== null
        }
        Binding {
          target: slotLoader.item
          property: "slotHeight"
          value: cell.height
          when: slotLoader.item !== null
        }
      }
    }
  }

  // ---------------------------------------------------------------- slide/fade
  Component {
    id: slideSlot

    Item {
      id: slideRoot
      property string targetChar: "0"
      property real slotWidth: width
      property real slotHeight: height
      property bool ready: false
      readonly property real baseY: Math.round((slotHeight - incoming.height) / 2)
      readonly property real travel: Math.ceil(slotHeight * 0.55)

      Text {
        id: outgoing
        textFormat: Text.PlainText
        color: root.color
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.bold: root.bold
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: 0
      }

      Text {
        id: incoming
        textFormat: Text.PlainText
        text: "0"
        color: root.color
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.bold: root.bold
        anchors.horizontalCenter: parent.horizontalCenter
        y: slideRoot.baseY
      }

      function snap() {
        slideAnim.stop()
        incoming.text = targetChar
        incoming.y = baseY
        incoming.opacity = 1
        outgoing.opacity = 0
        outgoing.y = baseY
      }

      Component.onCompleted: {
        snap()
        Qt.callLater(function() { slideRoot.ready = true })
      }

      onTargetCharChanged: {
        if (!ready) {
          snap()
          return
        }
        if (!root.animatedStyle || Style.reduceMotion || !root.visible || incoming.text === targetChar) {
          snap()
          return
        }
        outgoing.text = incoming.text
        incoming.text = targetChar
        outgoing.y = baseY
        outgoing.opacity = 1
        incoming.y = baseY + travel
        incoming.opacity = 0
        slideAnim.restart()
      }

      ParallelAnimation {
        id: slideAnim
        NumberAnimation {
          target: outgoing
          property: "y"
          to: slideRoot.baseY - slideRoot.travel
          duration: Style.duration(120)
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          target: outgoing
          property: "opacity"
          to: 0
          duration: Style.duration(100)
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          target: incoming
          property: "y"
          to: slideRoot.baseY
          duration: Style.duration(140)
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          target: incoming
          property: "opacity"
          to: 1
          duration: Style.duration(140)
          easing.type: Easing.OutCubic
        }
        onFinished: outgoing.opacity = 0
      }
    }
  }

  // ------------------------------------------------------------ odometer/rolling
  Component {
    id: odometerSlot

    Item {
      id: odoRoot
      property string targetChar: "0"
      property real slotWidth: width
      property real slotHeight: height
      property bool ready: false
      property int pos: 0
      property int lastDigit: 0
      readonly property int rows: 30
      readonly property int base: 10
      readonly property real cellH: Math.max(1, root.cellHeight)

      clip: true

      function normalize() {
        var n = ((Math.round(pos) % 10) + 10) % 10
        if (n !== pos) pos = n
      }

      Component.onCompleted: {
        var d = parseInt(targetChar)
        if (!isFinite(d)) d = 0
        pos = d
        lastDigit = d
        Qt.callLater(function() { odoRoot.ready = true })
      }

      onTargetCharChanged: {
        var d = parseInt(targetChar)
        if (!isFinite(d)) return
        if (!ready) {
          pos = d
          lastDigit = d
          return
        }
        if (d === lastDigit) return

        var delta = (d - lastDigit + 10) % 10
        if (delta > 5) delta -= 10
        lastDigit = d

        var startPos = Math.round(pos)
        var target = startPos + delta
        if (!root.animatedStyle || Style.reduceMotion || !root.visible) {
          odoAnim.stop()
          pos = target
          normalize()
          return
        }
        odoAnim.stop()
        pos = startPos
        odoAnim.from = startPos
        odoAnim.to = target
        odoAnim.restart()
      }

      NumberAnimation {
        id: odoAnim
        target: odoRoot
        property: "pos"
        duration: Style.duration(170)
        easing.type: Easing.OutCubic
        onFinished: odoRoot.normalize()
      }

      Text {
        id: reel
        textFormat: Text.PlainText
        text: {
          var s = ""
          for (var i = 0; i < odoRoot.rows; i++)
            s += String(i % 10) + (i < odoRoot.rows - 1 ? "\n" : "")
          return s
        }
        color: root.color
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.bold: root.bold
        lineHeight: odoRoot.cellH
        lineHeightMode: Text.FixedHeight
        x: Math.round((odoRoot.slotWidth - implicitWidth) / 2)
        y: -(odoRoot.pos + odoRoot.base) * odoRoot.cellH
      }
    }
  }

  // ------------------------------------------------------------ flip/split-flap
  Component {
    id: flipSlot

    Item {
      id: flipRoot
      property string targetChar: "0"
      property real slotWidth: width
      property real slotHeight: height
      property bool ready: false
      property real fold: 1

      Rectangle {
        id: card
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: Math.min(4, Math.max(2, Math.round(root.fontSize * 0.12)))
        color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.10)
        border.width: 1
        border.color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.18)

        Text {
          id: digit
          textFormat: Text.PlainText
          text: "0"
          color: root.color
          font.family: root.fontFamily
          font.pixelSize: root.fontSize
          font.bold: root.bold
          anchors.centerIn: parent
          transform: Scale {
            origin.x: digit.width / 2
            origin.y: digit.height / 2
            yScale: flipRoot.fold
          }
        }
      }

      function snap() {
        flipAnim.stop()
        digit.text = targetChar
        fold = 1
      }

      Component.onCompleted: {
        digit.text = targetChar
        fold = 1
        Qt.callLater(function() { flipRoot.ready = true })
      }

      onTargetCharChanged: {
        if (!ready) {
          digit.text = targetChar
          fold = 1
          return
        }
        if (!root.animatedStyle || Style.reduceMotion || !root.visible || digit.text === targetChar) {
          snap()
          return
        }
        flipAnim.restart()
      }

      SequentialAnimation {
        id: flipAnim
        NumberAnimation {
          target: flipRoot
          property: "fold"
          from: 1
          to: 0
          duration: Style.duration(70)
          easing.type: Easing.OutCubic
        }
        ScriptAction { script: digit.text = flipRoot.targetChar }
        NumberAnimation {
          target: flipRoot
          property: "fold"
          from: 0
          to: 1
          duration: Style.duration(90)
          easing.type: Easing.OutCubic
        }
      }
    }
  }
}
