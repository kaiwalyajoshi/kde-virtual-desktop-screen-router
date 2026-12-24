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

    return {
        desktop: desktops[index],
        screen: screens[index % screens.length]
    };
}

function switchDesktopOnScreen(desktop, screen) {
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
    const target = resolveTarget(desktopNumber);
    if (!target) {
        return;
    }

    switchDesktopOnScreen(target.desktop, target.screen);
    focusTopWindowOn(target.desktop, target.screen);
}

function moveActiveWindowToDesktop(desktopNumber) {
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
    if (win.tile !== null && win.tile !== undefined) {
        win.tile = null;
    }

    win.desktops = [target.desktop];

    if (typeof workspace.sendClientToScreen === "function") {
        workspace.sendClientToScreen(win, target.screen);
    }

    switchDesktopOnScreen(target.desktop, target.screen);
    workspace.activeWindow = win;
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
