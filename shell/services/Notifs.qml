pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Notification server and the pop-ups shown on screen, ours included.
Singleton {
    id: root

    // {key, icon (theme name), image (url), glyph, title, body, timeout (0 = stays), notif}
    property var popups: []
    property int seq: 0

    function push(p) {
        p.key = ++seq;
        const list = popups.concat(p);
        const old = list.splice(0, Math.max(0, list.length - 3));
        popups = list;
        for (const o of old)
            o.notif?.expire();
    }
    function say(glyph, title, body) { push({ glyph: glyph, title: title, body: body, timeout: 5500, notif: null }); }
    function drop(key, byUser) {
        const n = popups.find(x => x.key === key)?.notif;
        popups = popups.filter(x => x.key !== key);
        if (byUser)
            n?.dismiss();
        else
            n?.expire();
    }

    NotificationServer {
        bodySupported: true
        imageSupported: true
        actionsSupported: true
        onNotification: n => {
            n.tracked = true;
            const entry = DesktopEntries.heuristicLookup(n.desktopEntry || n.appName);
            const plain = n.body.replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&amp;/g, "&");
            n.closed.connect(() => root.popups = root.popups.filter(p => p.notif !== n));
            // A bare icon name arrives as this url, which would draw a placeholder when the theme lacks it.
            const named = n.image.startsWith("image://icon/") ? n.image.slice(13).split("?")[0] : "";
            root.push({
                glyph: "msg", icon: [named, n.appIcon, entry?.icon].find(i => i && Apps.icon(i)) ?? "", image: named ? "" : n.image, title: n.summary || n.appName, body: plain, notif: n,
                timeout: n.urgency === NotificationUrgency.Critical || n.expireTimeout === 0 ? 0 : n.expireTimeout > 0 ? n.expireTimeout : 5500
            });
        }
    }

    Connections {
        target: Daemon
        function onError(message) {
            if (!Ui.takesErrors)
                root.say("x", "Something went wrong", message);
        }
        function onLost() { root.say("restart", "Desktop service stopped", "Restarting it. Your settings are safe."); }
    }
}
