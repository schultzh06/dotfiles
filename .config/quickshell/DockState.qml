pragma Singleton
import QtQuick

// Per-screen dock visibility, published by each Dock instance so other
// per-screen surfaces (e.g. SuperHints, which sits its bottom arrow above
// a showing dock) can react to it without reaching across Variants.
QtObject {
    // screen name -> bool. Reassigned (not mutated) on every change so
    // bindings on it actually re-evaluate.
    property var shownByScreen: ({})

    function setShown(screenName, shown) {
        if (!screenName || shownByScreen[screenName] === shown) return;
        var next = Object.assign({}, shownByScreen);
        next[screenName] = shown;
        shownByScreen = next;
    }
}
