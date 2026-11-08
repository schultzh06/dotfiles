pragma Singleton
import QtQuick

// Focus a specific window from the shell (dock icon/preview/context menu).
// Toplevels here are Quickshell.Wayland Toplevels (wlr-foreign-toplevel);
// niri treats activate() as a real focus request, which scrolls an
// off-screen column into view and switches workspace/monitor as needed.
QtObject {
    // Returns true if a focus request was actually sent.
    function focus(toplevel) {
        if (!toplevel) return false;
        toplevel.activate();
        return true;
    }
}
