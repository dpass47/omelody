import QtQuick

// Silky inertial wheel & touchpad scrolling for Flickable, ListView, and GridView.
// Accumulates rapid mouse-wheel notches into a single velvet OutQuart glide,
// keeps precision touchpad pixel scrolling crisp and responsive, stops immediately
// on scrollbar/touch drag, and snaps cleanly when reducedMotion is enabled.
WheelHandler {
    id: root

    required property Flickable flickable
    property int orientation: Qt.Vertical
    property real stepSize: 112
    property int duration: 250
    property bool reducedMotion: backend ? backend.reducedMotion : false

    property real targetPos: 0
    property bool animatingScroll: false

    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    target: null

    readonly property bool isHorizontal: root.orientation === Qt.Horizontal

    function minPos() {
        return root.isHorizontal ? root.flickable.originX : root.flickable.originY
    }

    function maxPos() {
        if (root.isHorizontal)
            return root.flickable.originX + Math.max(0, root.flickable.contentWidth - root.flickable.width)
        return root.flickable.originY + Math.max(0, root.flickable.contentHeight - root.flickable.height)
    }

    function currentPos() {
        return root.isHorizontal ? root.flickable.contentX : root.flickable.contentY
    }

    function setPos(value) {
        if (root.isHorizontal)
            root.flickable.contentX = value
        else
            root.flickable.contentY = value
    }

    function clampPos(value) {
        return Math.max(minPos(), Math.min(maxPos(), value))
    }

    function cancel() {
        if (scrollAnim.running)
            scrollAnim.stop()
        root.animatingScroll = false
        root.targetPos = currentPos()
    }

    function scrollTo(value, customDuration) {
        const clamped = clampPos(value)
        root.targetPos = clamped
        if (root.reducedMotion || (customDuration !== undefined && customDuration <= 0)) {
            if (scrollAnim.running)
                scrollAnim.stop()
            root.animatingScroll = false
            setPos(clamped)
            return
        }
        scrollAnim.stop()
        scrollAnim.duration = customDuration !== undefined ? customDuration : root.duration
        scrollAnim.from = currentPos()
        scrollAnim.to = clamped
        root.animatingScroll = true
        scrollAnim.start()
    }

    readonly property Connections dragGuard: Connections {
        target: root.flickable
        function onDraggingChanged() {
            if (root.flickable.dragging)
                root.cancel()
        }
        function onFlickingChanged() {
            if (root.flickable.flicking)
                root.cancel()
        }
    }

    readonly property NumberAnimation scrollAnim: NumberAnimation {
        target: root.flickable
        property: root.isHorizontal ? "contentX" : "contentY"
        duration: root.duration
        easing.type: Easing.OutQuart
        onStopped: root.animatingScroll = false
    }

    onWheel: function(event) {
        if (!root.flickable) {
            event.accepted = false
            return
        }
        const lo = minPos()
        const hi = maxPos()
        if (hi <= lo + 0.5) {
            event.accepted = false
            return
        }

        const pixelRaw = root.isHorizontal
                         ? (event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.pixelDelta.y)
                         : event.pixelDelta.y
        const angleRaw = root.isHorizontal
                         ? (event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y)
                         : event.angleDelta.y

        if (pixelRaw === 0 && angleRaw === 0) {
            event.accepted = false
            return
        }

        const isPrecisionTouchpad = pixelRaw !== 0
        const delta = isPrecisionTouchpad
                      ? pixelRaw * 1.15
                      : (angleRaw / 120.0) * root.stepSize

        // Start from targetPos while a smooth glide is already active so rapid wheel notches
        // accumulate seamlessly; otherwise sync from the actual viewport position.
        const basePos = root.animatingScroll ? root.targetPos : currentPos()
        const nextPos = clampPos(basePos - delta)

        if (Math.abs(nextPos - currentPos()) < 0.25 && !root.animatingScroll) {
            event.accepted = false
            return
        }

        if (root.reducedMotion) {
            scrollAnim.stop()
            root.animatingScroll = false
            root.targetPos = nextPos
            setPos(nextPos)
        } else if (isPrecisionTouchpad) {
            // Precision touchpad: ultra-responsive short glide (85ms) for silk without lag.
            scrollTo(nextPos, 85)
        } else {
            // Discrete mouse wheel: smooth velvet OutQuart deceleration.
            scrollTo(nextPos, root.duration)
        }
        event.accepted = true
    }
}
