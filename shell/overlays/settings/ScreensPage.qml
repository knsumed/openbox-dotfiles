import QtQuick
import qs.components
import qs.services

// Works on a copy; nothing changes before "Apply layout".
Column {
    id: root

    property var draft: []
    property int sel: 0
    readonly property var cur: draft[sel] ?? null
    readonly property int onCount: draft.filter(s => s.on).length
    spacing: 6

    function load() {
        const list = Daemon.screens.filter(s => s.connected).map(s => {
            const c = JSON.parse(JSON.stringify(s));
            if (!c.width || !c.height) { // an unused screen has no size yet
                c.width = c.modes[0]?.width ?? 1920;
                c.height = c.modes[0]?.height ?? 1080;
                c.hz = c.modes[0]?.hz[0] ?? 60;
            }
            return c;
        });
        // Unused screens all report 0,0: line them up after the used ones.
        let end = Math.max(0, ...list.filter(s => s.on).map(s => s.x + s.width));
        for (const s of list.filter(s => !s.on)) {
            s.x = end;
            end += s.width;
        }
        draft = list;
        const p = draft.findIndex(s => s.primary);
        if (sel >= draft.length || !loaded)
            sel = Math.max(0, p);
        loaded = true;
    }
    property bool loaded: false
    Component.onCompleted: load()
    Connections { target: Daemon; function onScreensChanged() { root.load(); } }

    function change(i, patch, resnap) {
        const d = draft.slice();
        d[i] = Object.assign({}, d[i], patch);
        if (resnap && d[i].on)
            Object.assign(d[i], snap(d, i));
        draft = d;
    }

    // Moves screen i against the nearest free edge of another one, aligned when it is close to it.
    function snap(d, i) {
        const m = d[i], w = m.width, h = m.height, others = d.filter((s, j) => j !== i && s.on);
        const align = (v, a, L, l) => {
            v = Math.max(a - l + 200, Math.min(a + L - 200, v));
            const c = [a, a + L - l, a + (L - l) / 2].sort((p, q) => Math.abs(p - v) - Math.abs(q - v))[0];
            return Math.abs(c - v) < 220 ? c : v;
        };
        let best = null, bd = Infinity;
        for (const o of others)
            for (const [x, y] of [[o.x + o.width, align(m.y, o.y, o.height, h)], [o.x - w, align(m.y, o.y, o.height, h)], [align(m.x, o.x, o.width, w), o.y + o.height], [align(m.x, o.x, o.width, w), o.y - h]]) {
                if (others.some(t => x < t.x + t.width - 1 && x + w > t.x + 1 && y < t.y + t.height - 1 && y + h > t.y + 1))
                    continue;
                const dist = Math.hypot(x - m.x, y - m.y);
                if (dist < bd) {
                    bd = dist;
                    best = { x: Math.round(x), y: Math.round(y) };
                }
            }
        return best ?? { x: 0, y: 0 };
    }
    function apply() {
        const on = draft.filter(s => s.on), x0 = Math.min(...on.map(s => s.x)), y0 = Math.min(...on.map(s => s.y));
        Daemon.send({ cmd: "apply_screens", screens: draft.map(s => Object.assign({}, s, { x: s.x - x0, y: s.y - y0 })) });
    }

    // "60 Hz", with decimals only when two rates would look the same
    function rates(list) {
        return list.map(v => ({ value: v, text: (list.filter(o => Math.round(o) === Math.round(v)).length > 1 ? v.toFixed(2) : Math.round(v)) + " Hz" }));
    }
    readonly property var mode: cur?.modes.find(m => m.width === cur.width && m.height === cur.height) ?? null

    Rectangle {
        id: area
        visible: root.draft.length > 0
        width: parent.width
        height: 236
        radius: 28
        color: Theme.inset
        clip: true
        readonly property var box: {
            const d = root.draft;
            const x0 = Math.min(...d.map(s => s.x)), y0 = Math.min(...d.map(s => s.y));
            return { x: x0, y: y0, w: Math.max(...d.map(s => s.x + s.width)) - x0, h: Math.max(...d.map(s => s.y + s.height)) - y0 };
        }
        readonly property real k: Math.min((width - 50) / box.w, 196 / box.h, .1)
        readonly property real ox: (width - box.w * k) / 2 - box.x * k
        readonly property real oy: (height - box.h * k) / 2 - box.y * k
        Repeater {
            model: root.draft.length
            Press {
                id: mon
                required property int index
                readonly property var s: root.draft[index] ?? ({ x: 0, y: 0, width: 1, height: 1, name: "" })
                readonly property bool on: index === root.sel
                property var drag: null
                x: drag ? drag.x : s.x * area.k + area.ox
                y: drag ? drag.y : s.y * area.k + area.oy
                z: drag ? 2 : 1
                width: s.width * area.k
                height: s.height * area.k
                radius: 12
                label: `${s.name}, ${s.on ? s.width + " by " + s.height : "off"}`
                onClicked: root.sel = index
                Behavior on x { enabled: !mon.drag; NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Behavior on y { enabled: !mon.drag; NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.spring } }
                Rectangle {
                    anchors { fill: parent; margins: 1.5 }
                    radius: 12
                    color: !mon.s.on ? "transparent" : mon.on ? Theme.acc : Theme.track
                    border { width: mon.s.on ? 0 : 2; color: mon.on ? Theme.acc : Theme.track }
                }
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    component T: Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: !mon.s.on ? Theme.muted : mon.on ? Theme.accText : Theme.text }
                    T { text: mon.s.name; font.pixelSize: 14 }
                    T { text: mon.s.on ? mon.s.width + " × " + mon.s.height : "Off"; font.pixelSize: 12 }
                    T { visible: !!mon.s.on; text: Math.round(mon.s.hz) + " Hz"; font.pixelSize: 12 }
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point g
                    onPressed: e => { root.sel = mon.index; g = Qt.point(e.x, e.y); }
                    onPositionChanged: e => {
                        const p = mapToItem(area, e.x, e.y);
                        if (mon.drag || Math.hypot(e.x - g.x, e.y - g.y) > 3)
                            mon.drag = Qt.point(p.x - g.x, p.y - g.y);
                    }
                    onReleased: {
                        const d = mon.drag;
                        mon.drag = null;
                        if (d)
                            root.change(mon.index, { x: (d.x - area.ox) / area.k, y: (d.y - area.oy) / area.k }, true);
                    }
                }
            }
        }
    }
    Label {
        width: parent.width
        height: 42
        horizontalAlignment: Text.AlignHCenter
        color: Theme.muted
        font.pixelSize: 13
        text: root.draft.length ? "Drag a screen to match where it sits on your desk" : "Screens are not available: the desktop service is not running"
    }
    SettingRow {
        visible: root.cur !== null
        icon: "monitor"
        title: root.cur?.name ?? ""
        sub: root.cur?.on && root.onCount === 1 ? "The last active screen stays on" : root.cur?.primary ? "Main screen" : ""
        Bt { visible: !!root.cur?.on && !root.cur.primary; quiet: true; text: "Make main"; onClicked: root.draft = root.draft.map((s, i) => Object.assign({}, s, { primary: i === root.sel })) }
        Switch {
            visible: !(root.cur?.on && root.onCount === 1)
            on: !!root.cur?.on
            label: "Turn " + (root.cur?.name ?? "") + " on or off"
            onClicked: {
                const off = on, was = root.cur.primary;
                root.change(root.sel, { on: !off, primary: off ? false : was }, true);
                // the main screen must be one that is on
                if (off && was) {
                    const n = root.draft.findIndex(s => s.on);
                    root.change(n, { primary: true }, false);
                }
            }
        }
    }
    component Choice: SettingRow {
        id: choice
        property var options: []
        property var value
        signal picked(var value)
        Segmented { visible: choice.options.length <= 4; label: choice.title; options: visible ? choice.options : []; value: choice.value; onPicked: v => choice.picked(v) }
        Stepper { visible: choice.options.length > 4; label: choice.title; options: choice.options; value: choice.value; onPicked: v => choice.picked(v) }
    }
    Choice {
        visible: !!root.cur?.on
        title: "Resolution"
        options: root.cur?.modes.map(m => ({ value: m.width + "x" + m.height, text: m.width + " × " + m.height })) ?? []
        value: root.cur ? root.cur.width + "x" + root.cur.height : ""
        onPicked: v => {
            const m = root.cur.modes.find(m => m.width + "x" + m.height === v);
            root.change(root.sel, { width: m.width, height: m.height, hz: m.hz[0] }, root.onCount > 1);
        }
    }
    Choice {
        visible: !!root.cur?.on
        title: "Refresh rate"
        options: root.rates(root.mode?.hz ?? [])
        value: root.cur?.hz
        onPicked: v => root.change(root.sel, { hz: v }, false)
    }
    SettingRow { visible: root.cur !== null && !root.cur.on; title: (root.cur?.name ?? "") + " is off. Turn it on to change its resolution and refresh rate." }
    Item { width: 1; height: 2 }
    Bt { visible: root.cur !== null; anchors.right: parent.right; text: "Apply layout"; onClicked: root.apply() }
}
