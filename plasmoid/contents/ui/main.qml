import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    // Preferred compact representation right in the panel
    preferredRepresentation: fullRepresentation

    // Trigger reactive updates whenever any screen's active desktop changes
    property int updateRevision: 0

    // Physical screens sorted left-to-right (virtualX, virtualY, name)
    property var sortedScreens: {
        void updateRevision;
        const list = [];
        for (let i = 0; i < Qt.application.screens.length; i++) {
            const s = Qt.application.screens[i];
            list.push({
                name: s.name || ("Screen " + (i + 1)),
                x: s.virtualX !== undefined ? s.virtualX : 0,
                y: s.virtualY !== undefined ? s.virtualY : 0,
                width: s.width || 0,
                height: s.height || 0
            });
        }
        list.sort(function (a, b) {
            if (a.x !== b.x) return a.x - b.x;
            if (a.y !== b.y) return a.y - b.y;
            return String(a.name).localeCompare(String(b.name));
        });
        return list;
    }

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo

        onCurrentDesktopChanged: root.updateRevision++
        onCurrentDesktopForScreenChanged: function (screenName) {
            root.updateRevision++;
        }
        onNumberOfDesktopsChanged: root.updateRevision++
        onDesktopIdsChanged: root.updateRevision++
        onDesktopNamesChanged: root.updateRevision++
    }

    function desktopNumberForScreen(screenObj) {
        void root.updateRevision;
        if (!screenObj) {
            return "?";
        }
        const ids = virtualDesktopInfo.desktopIds;
        let currentId = virtualDesktopInfo.currentDesktopByScreenName(screenObj.name);
        if (currentId === undefined || currentId === null || currentId === "") {
            currentId = virtualDesktopInfo.currentDesktop;
        }
        const idx = ids.indexOf(currentId);
        return idx >= 0 ? String(idx + 1) : "?";
    }

    function desktopNameForScreen(screenObj) {
        void root.updateRevision;
        if (!screenObj) {
            return "";
        }
        const ids = virtualDesktopInfo.desktopIds;
        const names = virtualDesktopInfo.desktopNames;
        let currentId = virtualDesktopInfo.currentDesktopByScreenName(screenObj.name);
        if (currentId === undefined || currentId === null || currentId === "") {
            currentId = virtualDesktopInfo.currentDesktop;
        }
        const idx = ids.indexOf(currentId);
        return (idx >= 0 && idx < names.length) ? names[idx] : "";
    }

    // Check whether this panel's screen matches the given screen index/geometry
    function isCurrentPanelScreen(screenObj) {
        const g = Plasmoid.containment ? Plasmoid.containment.screenGeometry : null;
        if (!g || !screenObj) {
            return false;
        }
        return g.x === screenObj.x && g.y === screenObj.y;
    }

    // Update screen list if monitors are plugged/unplugged
    Connections {
        target: Qt.application
        function onScreensChanged() {
            root.updateRevision++;
        }
    }

    toolTipMainText: i18n("Screen Router Pager")
    toolTipSubText: {
        void root.updateRevision;
        const lines = [];
        for (let i = 0; i < root.sortedScreens.length; i++) {
            const s = root.sortedScreens[i];
            const num = root.desktopNumberForScreen(s);
            const name = root.desktopNameForScreen(s);
            lines.push(
                "Screen " + (i + 1) + " (" + s.name + "): Desktop " + num
                + (name && name !== ("Desktop " + num) ? " — " + name : "")
            );
        }
        return lines.join("\n");
    }

    fullRepresentation: Item {
        readonly property bool isVertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        readonly property int boxSpacing: Math.max(3, Kirigami.Units.smallSpacing)
        readonly property int boxSize: {
            if (isVertical) {
                return Math.max(20, Math.min(36, width - 4));
            }
            return Math.max(20, Math.min(36, height - 4));
        }

        implicitWidth: isVertical
            ? boxSize + 4
            : Math.max(1, root.sortedScreens.length) * boxSize + Math.max(0, root.sortedScreens.length - 1) * boxSpacing + 6
        implicitHeight: isVertical
            ? Math.max(1, root.sortedScreens.length) * boxSize + Math.max(0, root.sortedScreens.length - 1) * boxSpacing + 6
            : boxSize + 4

        Layout.minimumWidth: implicitWidth
        Layout.minimumHeight: implicitHeight
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight

        GridLayout {
            anchors.centerIn: parent
            rows: isVertical ? Math.max(1, root.sortedScreens.length) : 1
            columns: isVertical ? 1 : Math.max(1, root.sortedScreens.length)
            rowSpacing: boxSpacing
            columnSpacing: boxSpacing

            Repeater {
                model: root.sortedScreens

                delegate: Rectangle {
                    required property int index
                    required property var modelData

                    readonly property bool isHere: root.isCurrentPanelScreen(modelData)
                    readonly property string deskNum: root.desktopNumberForScreen(modelData)

                    Layout.preferredWidth: boxSize
                    Layout.preferredHeight: boxSize
                    width: boxSize
                    height: boxSize
                    radius: Math.max(4, Math.round(boxSize * 0.2))

                    color: isHere
                        ? Kirigami.Theme.highlightColor
                        : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                    border.width: isHere ? 1 : 1
                    border.color: isHere
                        ? Kirigami.Theme.highlightColor
                        : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.35)

                    Text {
                        anchors.centerIn: parent
                        text: deskNum
                        font.bold: true
                        font.pixelSize: Math.max(10, Math.round(boxSize * 0.52))
                        color: isHere ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    }
                }
            }
        }
    }
}
