// Virtual Desktop Screen Router for KDE Plasma 6
// Routes virtual desktops 1-9 across physical monitors sorted left-to-right
// using (desktopIndex % screenCount):
//   - 3 monitors: Screen 1 (1, 4, 7), Screen 2 (2, 5, 8), Screen 3 (3, 6, 9)
//   - 2 monitors: Screen 1 (1, 3, 5, 7, 9), Screen 2 (2, 4, 6, 8)
//   - 1 monitor:  Screen 1 (1-9)
//
// Compatible with Plasma native tiling and Stacklet: clears win.tile before
// calling workspace.sendClientToScreen() to avoid cross-monitor tile conflicts.

const MAX_SHORTCUT_DESKTOPS = 9;

let config = {
    desktopScreenMap: {},
    clearTileOnMove: true,
    showOsd: false
};

function parseDesktopScreenMap(raw) {
    const map = {};
    if (!raw || typeof raw !== "string") {
        return map;
    }
    const entries = raw.split(",");
    for (let i = 0; i < entries.length; i++) {
        const pair = entries[i].trim();
        if (!pair) {
            continue;
        }
        const eq = pair.indexOf("=");
        if (eq === -1) {
            continue;
        }
        const desktopNum = parseInt(pair.slice(0, eq).trim(), 10);
        const screenName = pair.slice(eq + 1).trim();
        if (desktopNum >= 1 && screenName) {
            map[desktopNum] = screenName;
        }
    }
    return map;
}

function loadConfig() {
    if (typeof readConfig !== "function") {
        return;
    }
    config = {
        desktopScreenMap: parseDesktopScreenMap(readConfig("desktopScreenMap", "")),
        clearTileOnMove: Boolean(readConfig("clearTileOnMove", true)),
        showOsd: Boolean(readConfig("showOsd", false))
    };
}

function isPerOutputDesktopsEnabled() {
    if (typeof options !== "undefined" && typeof options.perOutputVirtualDesktops === "boolean") {
        return options.perOutputVirtualDesktops;
    }
    if (typeof workspace !== "undefined" && typeof workspace.perOutputVirtualDesktops === "boolean") {
        return workspace.perOutputVirtualDesktops;
    }
    // If KWin JS does not expose the boolean directly, rely on the GUI/installer check
    return true;
}

function showOsdText(message, force) {
    if (!force && (!config.showOsd || typeof callDBus !== "function")) {
        return;
    }
    if (typeof callDBus !== "function") {
        return;
    }
    try {
        callDBus(
            "org.kde.plasmashell",
            "/org/kde/osdService",
            "org.kde.osdService",
            "showText",
            "preferences-desktop-virtual",
            message
        );
    } catch (err) {
        // Ignore OSD errors if plasmashell service is unavailable
    }
}

function getSortedScreens() {
    const screens = Array.from(workspace.screens);
    screens.sort(function (a, b) {
        const ax = a.geometry ? a.geometry.x : 0;
        const bx = b.geometry ? b.geometry.x : 0;
        if (ax !== bx) {
            return ax - bx;
        }
        const ay = a.geometry ? a.geometry.y : 0;
        const by = b.geometry ? b.geometry.y : 0;
        if (ay !== by) {
            return ay - by;
        }
        return String(a.name || "").localeCompare(String(b.name || ""));
    });
    return screens;
}

function resolveTarget(desktopNumber) {
    const index = desktopNumber - 1;
    const screens = getSortedScreens();
    const desktops = workspace.desktops;

    if (screens.length === 0 || index < 0 || index >= desktops.length) {
        return null;
    }

    let targetScreen = null;
    const mappedName = config.desktopScreenMap[desktopNumber];
    if (mappedName) {
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === mappedName) {
                targetScreen = screens[i];
                break;
            }
        }
    }

    if (!targetScreen) {
        targetScreen = screens[index % screens.length];
    }

    return {
        desktop: desktops[index],
        screen: targetScreen
    };
}

function switchDesktopOnScreen(desktop, screen) {
    if (typeof workspace.setCurrentDesktopForScreen === "function") {
        workspace.setCurrentDesktopForScreen(desktop, screen);
        return;
    }
    if (typeof workspace.setCurrentDesktop === "function") {
        try {
            workspace.setCurrentDesktop(desktop, screen);
            return;
        } catch (err) {
            // Fallback for older Plasma 6 builds without per-screen overload
        }
    }
    workspace.currentDesktop = desktop;
}

function isFocusableCandidate(win) {
    if (!win) {
        return false;
    }
    if (win.minimized || win.hidden) {
        return false;
    }
    if (win.desktopWindow || win.dock || win.notification || win.onScreenDisplay || win.specialWindow) {
        return false;
    }
    if (win.skipTaskbar && !win.normalWindow) {
        return false;
    }
    return true;
}

function isWindowOnDesktop(win, desktop) {
    if (win.onAllDesktops) {
        return true;
    }
    if (!win.desktops || win.desktops.length === 0) {
        return true;
    }
    for (let i = 0; i < win.desktops.length; i++) {
        if (win.desktops[i] === desktop) {
            return true;
        }
    }
    return false;
}

function focusTopWindowOn(desktop, screen) {
    const stack = workspace.stackingOrder;
    if (!stack || stack.length === 0) {
        return;
    }

    for (let i = stack.length - 1; i >= 0; i--) {
        const win = stack[i];
        if (!isFocusableCandidate(win)) {
            continue;
        }
        if (win.output !== screen) {
            continue;
        }
        if (!isWindowOnDesktop(win, desktop)) {
            continue;
        }
        workspace.activeWindow = win;
        return;
    }
}

function isMovableWindow(win) {
    if (!win) {
        return false;
    }
    if (win.desktopWindow || win.dock || win.notification || win.onScreenDisplay || win.specialWindow) {
        return false;
    }
    return true;
}

function focusDesktop(desktopNumber) {
    if (!isPerOutputDesktopsEnabled()) {
        showOsdText("Enable 'Switch desktops independently for each screen' in Virtual Desktops", true);
        return;
    }

    const target = resolveTarget(desktopNumber);
    if (!target) {
        return;
    }

    switchDesktopOnScreen(target.desktop, target.screen);
    focusTopWindowOn(target.desktop, target.screen);
    showOsdText("Desktop " + desktopNumber + " \u2192 " + (target.screen.name || "Screen"));
}

function moveActiveWindowToDesktop(desktopNumber) {
    if (!isPerOutputDesktopsEnabled()) {
        showOsdText("Enable 'Switch desktops independently for each screen' in Virtual Desktops", true);
        return;
    }

    const win = workspace.activeWindow;
    if (!isMovableWindow(win)) {
        return;
    }

    const target = resolveTarget(desktopNumber);
    if (!target) {
        return;
    }

    // Clear any native tile before moving across monitors to avoid geometry
    // conflicts with Plasma's tiling engine or auto-tilers like Stacklet.
    if (config.clearTileOnMove && win.tile !== null && win.tile !== undefined) {
        win.tile = null;
    }

    win.desktops = [target.desktop];

    if (typeof workspace.sendClientToScreen === "function") {
        workspace.sendClientToScreen(win, target.screen);
    }

    switchDesktopOnScreen(target.desktop, target.screen);
    workspace.activeWindow = win;
    showOsdText("Moved to Desktop " + desktopNumber + " (" + (target.screen.name || "Screen") + ")");
}

loadConfig();
if (typeof options !== "undefined" && options.configChanged && typeof options.configChanged.connect === "function") {
    options.configChanged.connect(loadConfig);
}

for (let n = 1; n <= MAX_SHORTCUT_DESKTOPS; n++) {
    const desktopNumber = n;
    registerShortcut(
        "VirtualDesktopScreenRouter: Switch to Desktop " + desktopNumber,
        "Screen Router: Switch to Desktop " + desktopNumber,
        "Ctrl+" + desktopNumber,
        function () {
            focusDesktop(desktopNumber);
        }
    );

    registerShortcut(
        "VirtualDesktopScreenRouter: Window to Desktop " + desktopNumber,
        "Screen Router: Move Window to Desktop " + desktopNumber,
        "Ctrl+Shift+" + desktopNumber,
        function () {
            moveActiveWindowToDesktop(desktopNumber);
        }
    );
}
