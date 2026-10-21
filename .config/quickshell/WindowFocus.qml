pragma Singleton
import QtQuick
import Quickshell.Hyprland

// Focus a specific window from the shell (expo tiles, dock icon/preview/
// context menu). Uses a real Hyprland focus dispatch by address rather than
// the toplevel's wayland.activate(): activation is a "soft" focus request,
// and the scrolling layout only scrolls a soft-focused window into view if
// enough of it is already visible (scrolling:follow_min_visible) -- a
// window in an off-screen column got focus but stayed off-screen. A
// dispatch counts as hard input, which always scrolls to it (switching
// workspace/monitor as needed). Falls back to activate() only while the
// address hasn't arrived yet.
QtObject {
    // Returns true if a focus request was actually sent.
    function focus(toplevel) {
        if (!toplevel) return false;
        var addr = String(toplevel.address || "");
        if (addr) {
            if (addr.indexOf("0x") !== 0) addr = "0x" + addr;
            Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + addr + "\" })");
            return true;
        }
        if (toplevel.wayland) {
            toplevel.wayland.activate();
            return true;
        }
        return false;
    }
}
