#!/usr/bin/env node
"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const MAIN_JS = path.resolve(__dirname, "..", "contents", "code", "main.js");
const SOURCE = fs.readFileSync(MAIN_JS, "utf8");

function makeEnv(opts = {}) {
    const screens = opts.screens || [
        { name: "DP-1", geometry: { x: 6400, y: 0 } },
        { name: "HDMI-A-1", geometry: { x: 2560, y: 0 } },
        { name: "eDP-1", geometry: { x: 0, y: 540 } },
    ];
    const desktops = opts.desktops || Array.from({ length: 9 }, (_, i) => ({ name: "Desktop " + (i + 1) }));
    const cfg = Object.assign(
        { desktopScreenMap: "", clearTileOnMove: true, showOsd: false },
        opts.config || {}
    );
    const calls = [];
    const shortcuts = {};
    let configChangedCb = null;

    const workspace = {
        screens,
        desktops,
        stackingOrder: opts.stackingOrder || [],
        activeWindow: opts.activeWindow !== undefined ? opts.activeWindow : null,
        activeScreen: opts.activeScreen || screens[0],
        set currentDesktop(d) {
            calls.push(["currentDesktop", d.name]);
        },
        sendClientToScreen(w, s) {
            calls.push(["sendClientToScreen", w.tile, s.name]);
            w.output = s;
        },
    };

    if (opts.hasSetCurrentDesktopForScreen !== false) {
        workspace.setCurrentDesktopForScreen = function (d, s) {
            calls.push(["setCurrentDesktopForScreen", d.name, s.name]);
        };
    }
    if (opts.hasSetCurrentDesktop) {
        workspace.setCurrentDesktop = function (d, s) {
            calls.push(["setCurrentDesktop", d.name, s.name]);
        };
    }
    if (opts.workspacePerOutput !== undefined) {
        workspace.perOutputVirtualDesktops = opts.workspacePerOutput;
    }

    const options = {
        configChanged: {
            connect(fn) {
                configChangedCb = fn;
            },
        },
    };
    if (opts.optionsPerOutput !== undefined) {
        options.perOutputVirtualDesktops = opts.optionsPerOutput;
    }

    const ctx = {
        workspace,
        options,
        readConfig: (k, d) => (k in cfg ? cfg[k] : d),
        callDBus: (...args) => calls.push(["osd", args[5]]),
        registerShortcut(id, desc, key, cb) {
            shortcuts[key] = { id, desc, cb };
        },
    };

    vm.runInNewContext(SOURCE, ctx);
    return {
        workspace,
        screens,
        desktops,
        cfg,
        calls,
        shortcuts,
        reloadConfig: () => configChangedCb && configChangedCb(),
    };
}

let passed = 0;
function test(name, fn) {
    fn();
    passed++;
    console.log("  PASS:", name);
}

console.log("=== main.js tests ===");

test("registers all 18 Ctrl+[1-9] and Ctrl+Shift+[1-9] shortcuts", () => {
    const env = makeEnv();
    for (let n = 1; n <= 9; n++) {
        assert.ok(env.shortcuts["Ctrl+" + n], "Missing Ctrl+" + n);
        assert.ok(env.shortcuts["Ctrl+Shift+" + n], "Missing Ctrl+Shift+" + n);
    }
    assert.strictEqual(Object.keys(env.shortcuts).length, 18);
});

test("sorts 3 monitors left-to-right and routes desktops round-robin", () => {
    const env = makeEnv({ activeScreen: { name: "DP-1" } });
    const expected = ["eDP-1", "HDMI-A-1", "DP-1"];
    for (let n = 1; n <= 9; n++) {
        env.calls.length = 0;
        env.shortcuts["Ctrl+" + n].cb();
        assert.deepStrictEqual(env.calls, [
            ["setCurrentDesktopForScreen", "Desktop " + n, expected[(n - 1) % 3]],
        ]);
    }
});

test("tie-breaks screen sorting by geometry.y then output name", () => {
    const env = makeEnv({
        screens: [
            { name: "DP-2", geometry: { x: 0, y: 1080 } },
            { name: "DP-1", geometry: { x: 0, y: 0 } },
            { name: "DP-0", geometry: { x: 0, y: 0 } },
        ],
    });
    env.shortcuts["Ctrl+1"].cb();
    env.shortcuts["Ctrl+2"].cb();
    env.shortcuts["Ctrl+3"].cb();
    assert.deepStrictEqual(env.calls, [
        ["setCurrentDesktopForScreen", "Desktop 1", "DP-0"],
        ["setCurrentDesktopForScreen", "Desktop 2", "DP-1"],
        ["setCurrentDesktopForScreen", "Desktop 3", "DP-2"],
    ]);
});

test("routes desktops cleanly on 2-monitor and 1-monitor setups", () => {
    const two = makeEnv({
        screens: [
            { name: "HDMI-A-1", geometry: { x: 1920, y: 0 } },
            { name: "eDP-1", geometry: { x: 0, y: 0 } },
        ],
    });
    two.shortcuts["Ctrl+1"].cb();
    two.shortcuts["Ctrl+2"].cb();
    two.shortcuts["Ctrl+3"].cb();
    assert.deepStrictEqual(two.calls, [
        ["setCurrentDesktopForScreen", "Desktop 1", "eDP-1"],
        ["setCurrentDesktopForScreen", "Desktop 2", "HDMI-A-1"],
        ["setCurrentDesktopForScreen", "Desktop 3", "eDP-1"],
    ]);

    const one = makeEnv({ screens: [{ name: "eDP-1", geometry: { x: 0, y: 0 } }] });
    one.shortcuts["Ctrl+5"].cb();
    assert.deepStrictEqual(one.calls, [
        ["setCurrentDesktopForScreen", "Desktop 5", "eDP-1"],
    ]);
});

test("respects explicit desktopScreenMap and falls back if monitor disconnected", () => {
    const env = makeEnv({ config: { desktopScreenMap: "1=DP-1,2=MISSING-OUTPUT" } });
    env.shortcuts["Ctrl+1"].cb();
    env.shortcuts["Ctrl+2"].cb();
    assert.deepStrictEqual(env.calls, [
        ["setCurrentDesktopForScreen", "Desktop 1", "DP-1"],
        ["setCurrentDesktopForScreen", "Desktop 2", "HDMI-A-1"],
    ]);
});

test("falls back from setCurrentDesktopForScreen -> setCurrentDesktop -> currentDesktop", () => {
    const mid = makeEnv({
        hasSetCurrentDesktopForScreen: false,
        hasSetCurrentDesktop: true,
    });
    mid.shortcuts["Ctrl+1"].cb();
    assert.deepStrictEqual(mid.calls, [
        ["setCurrentDesktop", "Desktop 1", "eDP-1"],
    ]);

    const old = makeEnv({
        hasSetCurrentDesktopForScreen: false,
        hasSetCurrentDesktop: false,
    });
    old.shortcuts["Ctrl+1"].cb();
    assert.deepStrictEqual(old.calls, [
        ["currentDesktop", "Desktop 1"],
    ]);
});

test("focuses top focusable window on target (desktop, screen), skipping special windows", () => {
    const screens = [
        { name: "eDP-1", geometry: { x: 0, y: 0 } },
        { name: "HDMI-A-1", geometry: { x: 2560, y: 0 } },
    ];
    const desktops = [{ name: "D1" }, { name: "D2" }];
    const goodWin = { normalWindow: true, minimized: false, hidden: false, output: screens[1], desktops: [desktops[1]] };
    const minimizedWin = { normalWindow: true, minimized: true, hidden: false, output: screens[1], desktops: [desktops[1]] };
    const dockWin = { dock: true, normalWindow: false, output: screens[1], desktops: [desktops[1]] };
    const env = makeEnv({
        screens,
        desktops,
        stackingOrder: [goodWin, minimizedWin, dockWin],
        activeWindow: null,
    });
    env.shortcuts["Ctrl+2"].cb();
    assert.strictEqual(env.workspace.activeWindow, goodWin);
});

test("clears win.tile before sendClientToScreen when clearTileOnMove is true", () => {
    const env = makeEnv();
    const win = { normalWindow: true, tile: { id: "stacklet-tile" }, desktops: [env.desktops[0]], output: env.screens[2] };
    env.workspace.activeWindow = win;
    env.shortcuts["Ctrl+Shift+3"].cb();
    assert.strictEqual(env.calls[0][0], "sendClientToScreen");
    assert.strictEqual(env.calls[0][1], null, "tile must be cleared before sendClientToScreen");
    assert.strictEqual(env.calls[0][2], "DP-1");
    assert.strictEqual(win.desktops[0], env.desktops[2]);
    assert.strictEqual(env.workspace.activeWindow, win);
});

test("preserves win.tile when clearTileOnMove is false after configChanged", () => {
    const env = makeEnv();
    env.cfg.clearTileOnMove = false;
    env.cfg.desktopScreenMap = "1=HDMI-A-1";
    env.reloadConfig();
    const tileObj = { id: "keep" };
    const win = { normalWindow: true, tile: tileObj, desktops: [env.desktops[0]], output: env.screens[0] };
    env.workspace.activeWindow = win;
    env.shortcuts["Ctrl+Shift+1"].cb();
    assert.strictEqual(env.calls[0][1], tileObj);
    assert.strictEqual(env.calls[0][2], "HDMI-A-1");
});

test("ignores special/immovable windows on Ctrl+Shift+[1-9]", () => {
    const env = makeEnv();
    env.workspace.activeWindow = { dock: true, tile: { id: "x" }, desktops: [env.desktops[0]] };
    env.shortcuts["Ctrl+Shift+2"].cb();
    assert.deepStrictEqual(env.calls, []);
});

test("blocks switching and moving with forced OSD warning when perOutputVirtualDesktops is false", () => {
    const env = makeEnv({ optionsPerOutput: false, config: { showOsd: false } });
    env.workspace.activeWindow = { normalWindow: true, tile: null, desktops: [env.desktops[0]] };
    env.shortcuts["Ctrl+1"].cb();
    env.shortcuts["Ctrl+Shift+1"].cb();
    assert.strictEqual(env.calls.length, 2);
    assert.strictEqual(env.calls[0][0], "osd");
    assert.strictEqual(env.calls[1][0], "osd");
});

test("emits OSD notification when showOsd is true", () => {
    const env = makeEnv({ config: { showOsd: true } });
    env.shortcuts["Ctrl+1"].cb();
    assert.strictEqual(env.calls.some((c) => c[0] === "osd"), true);
});

console.log(`main.js: ${passed} tests passed`);
