pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The notification daemon (replaces mako): owns org.freedesktop.Notifications,
// feeds the popups (modules/NotificationPopups.qml, window in shell.qml) and
// the sidebar's history (modules/NotificationList.qml).
//
// - `popups` is a ListModel of { nid } so the popup column's Repeater only
//   creates/destroys the card that changed; the live Notification objects are
//   looked up in `live` by id.
// - `history` is a plain array of snapshots (newest first, `historyMax`),
//   saved to $XDG_STATE_HOME/quickshell-flat/notifications.json so it
//   survives restarts. A live entry (still tracked by the server) keeps its
//   actions; restored ones are text only.
// - A notification that replaces an earlier one (same id) updates its card
//   and history entry in place instead of stacking.
// - Popups go to the focused output, unless a fullscreen window is focused
//   there: then another screen without one, else only critical ones show.
//   The screen is picked when the first popup appears and kept until the
//   column empties, so popups don't hop as the cursor crosses screens.
// - Do not disturb / locked: only critical notifications pop up; everything
//   still lands in the history.
QtObject {
    id: root

    readonly property int historyMax: 50
    readonly property int popupMax: 5
    // Default display time per urgency when the app doesn't set one (ms,
    // 0 = until dismissed).
    readonly property var defaultTimeouts: [4000, 6000, 0]

    property var live: ({})
    property var history: []
    property ListModel popups: ListModel {}
    property string popupScreen: ""
    property bool dnd: false
    readonly property int count: history.length

    property NotificationServer server: NotificationServer {
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: true
        inlineReplySupported: true
        onNotification: n => root.receive(n)
    }

    function urgencyName(u) {
        return u === NotificationUrgency.Critical ? "critical"
            : u === NotificationUrgency.Low ? "low" : "normal";
    }

    function timeoutFor(n) {
        if (n.expireTimeout > 0) return n.expireTimeout;
        if (n.expireTimeout === 0) return 0;
        var u = n.urgency === NotificationUrgency.Critical ? 2 : n.urgency === NotificationUrgency.Low ? 0 : 1;
        return defaultTimeouts[u];
    }

    // image:// URLs (pixel data from the app) don't survive a restart.
    function persistableImage(s) {
        return s && (s.startsWith("/") || s.startsWith("file://")) ? s : "";
    }

    function snapshot(n) {
        return {
            id: n.id,
            appName: n.appName || "",
            appIcon: n.appIcon || "",
            desktopEntry: n.desktopEntry || "",
            image: n.image || "",
            summary: n.summary || "",
            body: n.body || "",
            urgency: urgencyName(n.urgency),
            time: Date.now(),
            live: true
        };
    }

    function receive(n) {
        n.tracked = true;
        var replacing = !!live[n.id];
        var l = Object.assign({}, live);
        l[n.id] = n;
        live = l;

        if (!n.transient) {
            var h = history.filter(e => !(e.live && e.id === n.id));
            h.unshift(snapshot(n));
            history = h.slice(0, historyMax);
            save();
        }
        if (!replacing) watch(n);

        var critical = n.urgency === NotificationUrgency.Critical;
        if ((dnd || LockState.locked) && !critical) return;
        var idx = indexOfPopup(n.id);
        if (idx >= 0) {
            popups.setProperty(idx, "gen", popups.get(idx).gen + 1);
            return;
        }
        if (popups.count === 0 || !screenUsable(popupScreen)) popupScreen = pickScreen(critical);
        if (popupScreen === "") return;
        popups.insert(0, { nid: n.id, gen: 0 });
        // Over the cap: the oldest card times out early.
        if (popups.count > popupMax) popupOverflow(popups.get(popups.count - 1).nid);
    }
    // Cards listen for this to animate out instead of vanishing.
    signal popupOverflow(int nid)
    signal popupClosing(int nid)

    // A replacement (same id) arrives as property changes on the existing
    // object, not as a new `notification` signal: refresh its history entry
    // and restart its popup's timeout. Closing drops live-ness and the
    // reference.
    function watch(n) {
        var id = n.id;
        var changed = () => root.updated(n);
        n.summaryChanged.connect(changed);
        n.bodyChanged.connect(changed);
        n.hintsChanged.connect(changed);
        n.imageChanged.connect(changed);
        n.closed.connect(() => root.forget(id));
    }
    function updated(n) {
        if (!live[n.id]) return;
        var i = history.findIndex(e => e.live && e.id === n.id);
        if (i >= 0) {
            var h = history.slice();
            h[i] = Object.assign(snapshot(n), { time: h[i].time });
            history = h;
            save();
        }
        bumpTimer.ids[n.id] = true;
        bumpTimer.restart();
    }
    // Several properties change per replacement; one restart for all.
    property Timer bumpTimer: Timer {
        property var ids: ({})
        interval: 0
        onTriggered: {
            Object.keys(ids).forEach(k => {
                var idx = root.indexOfPopup(Number(k));
                if (idx >= 0) root.popups.setProperty(idx, "gen", root.popups.get(idx).gen + 1);
            });
            ids = {};
        }
    }

    function forget(id) {
        var l = Object.assign({}, live);
        delete l[id];
        live = l;
        var changed = false;
        var h = history.map(e => {
            if (e.live && e.id === id) { changed = true; return Object.assign({}, e, { live: false }); }
            return e;
        });
        if (changed) history = h;
        // Closed by the app: let its card animate out.
        if (indexOfPopup(id) >= 0) popupClosing(id);
    }

    function indexOfPopup(id) {
        for (var i = 0; i < popups.count; i++)
            if (popups.get(i).nid === id) return i;
        return -1;
    }

    // Called by a card once its exit animation is done.
    function removePopup(id) {
        var i = indexOfPopup(id);
        if (i >= 0) popups.remove(i);
        if (popups.count === 0) popupScreen = "";
    }

    function fullscreenOn(name) {
        var v = Wayfire.focusedOn(name);
        return v !== null && v.fullscreen;
    }
    function screenUsable(name) {
        return name !== "" && Quickshell.screens.some(s => s.name === name) && !fullscreenOn(name);
    }
    function pickScreen(critical) {
        var names = Quickshell.screens.map(s => s.name);
        var focused = Wayfire.focusedOutput || (names.length ? names[0] : "");
        if (screenUsable(focused)) return focused;
        var other = names.find(s => screenUsable(s));
        if (other) return other;
        return critical ? focused : "";
    }

    // ---- actions (cards and the sidebar list) ----

    // Default action (a click on the card body), if the app offered one.
    function activate(id) {
        var n = live[id];
        if (!n) return false;
        var a = n.actions.find(a => a.identifier === "default");
        if (!a) return false;
        a.invoke();
        return true;
    }
    function invoke(id, identifier) {
        var n = live[id];
        if (!n) return;
        var a = n.actions.find(a => a.identifier === identifier);
        if (a) a.invoke();
    }
    function reply(id, text) {
        var n = live[id];
        if (n && n.hasInlineReply) n.sendInlineReply(text);
    }
    // Closes the popup (timed out: expired, user: dismissed); the history
    // entry stays, text only.
    function closePopup(id, expired) {
        var n = live[id];
        if (n && !n.resident) {
            if (expired) n.expire(); else n.dismiss();
        }
    }
    // Remove from the history too (sidebar ×).
    function remove(id, time) {
        history = history.filter(e => !(e.id === id && e.time === time));
        var n = live[id];
        if (n) n.dismiss();
        save();
    }
    function clearHistory() {
        Object.keys(live).forEach(k => { var n = live[k]; if (n) n.dismiss(); });
        history = [];
        save();
    }
    function dismissAllPopups() {
        for (var i = 0; i < popups.count; i++) popupClosing(popups.get(i).nid);
    }
    function setDnd(on) {
        dnd = on;
        if (on) {
            for (var i = 0; i < popups.count; i++) {
                var n = live[popups.get(i).nid];
                if (!n || n.urgency !== NotificationUrgency.Critical) popupClosing(popups.get(i).nid);
            }
        }
        save();
    }

    // ---- persistence ----

    readonly property string statePath:
        (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/quickshell-flat/notifications.json"
    property bool _restored: false
    property FileView store: FileView {
        path: root.statePath
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.restore()
        onLoadFailed: root._restored = true
    }
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", statePath.replace(/\/[^\/]*$/, "")]);
        // Hot reload: the server kept its tracked notifications
        // (keepOnReload); pick them back up.
        server.trackedNotifications.values.forEach(n => {
            var l = Object.assign({}, live);
            l[n.id] = n;
            live = l;
            root.watch(n);
        });
        if (store.loaded) restore();
        history = history.map(e => live[e.id] ? Object.assign({}, e, { live: true }) : e);
    }
    function restore() {
        if (_restored) return;
        try {
            var d = JSON.parse(store.text());
            dnd = !!d.dnd;
            var restored = (d.history || []).map(e => Object.assign({}, e, {
                live: !!live[e.id], image: live[e.id] ? e.image : persistableImage(e.image)
            }));
            // Anything received before the file loaded stays on top.
            history = history.concat(restored).slice(0, historyMax);
        } catch (e) {}
        _restored = true;
    }
    function save() {
        if (!_restored) return;
        saveTimer.restart();
    }
    property Timer saveTimer: Timer {
        interval: 500
        onTriggered: {
            var data = {
                dnd: root.dnd,
                history: root.history.map(e => Object.assign({}, e, {
                    live: undefined, image: root.persistableImage(e.image)
                }))
            };
            root.store.setText(JSON.stringify(data));
        }
    }

    // `qs -p ~/.config/quickshell-flat ipc call notifications <fn>`
    property IpcHandler ipc: IpcHandler {
        target: "notifications"
        function dndToggle(): string { root.setDnd(!root.dnd); return root.dnd ? "on" : "off"; }
        function dndOn(): void { root.setDnd(true); }
        function dndOff(): void { root.setDnd(false); }
        function dismissAll(): void { root.dismissAllPopups(); }
        function clear(): void { root.clearHistory(); }
        function count(): int { return root.history.length; }
    }
}
