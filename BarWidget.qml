pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "components" as Components
import "lib/service" as Shared
import "lib/shortcuts" as Shortcuts
import "lib/UpdateInterval.js" as UpdateInterval
import "lib/BtopHumanizer.js" as BtopHumanizer
import "lib/IconGlyph.js" as IconGlyph

Panel {
    id: root
    moduleName: "ilyazar.btop"
    ipcTarget: moduleName

    property string page: "main"
    property int mainIndex: 0
    property int settingsIndex: 0
    property int creationIndex: 0
    property string customIconDraft: ""
    property string customIconError: ""
    property bool customIconLoadFailed: false
    property string updateDraft: "2000"
    property bool updateEditing: false
    property string pendingLaunch: ""
    property bool configSynced: false
    property var _telemetryService: null
    readonly property bool telemetryWanted: visible && (button.tooltipHovered || opened)
    readonly property string leftClick: pluginSettings.values.leftClick
    property color shortcutColor: Commons.Color.foreground

    // A replacement bar may not hand out services, serviceFor is null there.
    readonly property var activity: bar ? bar.shell?.serviceFor(moduleName) || Shared.SharedService.instance : null
    readonly property color foreground: bar ? bar.barForeground : Commons.Color.foreground
    readonly property color dim: Qt.darker(foreground, 1.5)
    readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
    readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
    readonly property int menuWidth: Style.space(304)
    readonly property int menuRowHeight: Style.space(36)
    readonly property string iconStyle: String(setting("iconStyle", "CPU"))
    readonly property string customIconPath: String(setting("customIconPath", ""))
    readonly property string customIconUrl: resolveIconPath(customIconPath)
    readonly property string openScript: localPath(Qt.resolvedUrl("helpers/open-btop.sh"))
    readonly property string helpScript: localPath(Qt.resolvedUrl("helpers/open-btop-help.sh"))
    readonly property string keybindingsScript: localPath(Qt.resolvedUrl("helpers/open-keybindings.sh"))
    readonly property string toggleScript: localPath(Qt.resolvedUrl("helpers/toggle-btop.sh"))
    readonly property string windowMode: String(setting("windowMode", "Floating"))
    readonly property bool transparentBackground: setting("transparentBackground", false) === true
    readonly property int updateMs: intSetting("updateMs", 2000, UpdateInterval.minimum, UpdateInterval.maximum)
    readonly property var updateDraftValue: UpdateInterval.parse(updateDraft)
    readonly property bool updateDraftInvalid: updateEditing && updateDraftValue === null
    readonly property bool updateAvailable: activity && activity.configReady && !activity.configBusy
    readonly property string procSorting: String(setting("procSorting", "cpu lazy"))
    readonly property bool procTree: setting("procTree", false) === true
    readonly property bool customIconInvalid: iconStyle === "Custom" && (customIconUrl === "" || customIconLoadFailed)
    readonly property var gpus: activity ? activity.gpus : []
    readonly property var defaultRendererGpu: gpus.find(function (gpu) {
        return gpu.defaultRenderer === true;
    })
    readonly property string gpuSummary: {
        var gpu = gpus.length === 1 ? gpus[0] : defaultRendererGpu;
        return gpu ? "GPU " + (gpu.status === "sleeping" ? "asleep" : percentage(gpu.usage)) : gpus.length + " GPUs";
    }
    readonly property string cpuTemperatureSuffix: " • " + temperature(activity ? activity.cpuTemperature : null)
    readonly property string tooltipMetrics: [customIconInvalid ? "Custom icon" : metricPrefix("RAM") + percentage(activity ? activity.memoryUsage : null), customIconInvalid ? "Unavailable" : metricPrefix("CPU") + percentage(activity ? activity.cpuUsage : null) + cpuTemperatureSuffix].concat(gpus.length ? gpuRows() : ["GPU: --"]).join("\n")
    readonly property var sortingChoices: ["cpu lazy", "cpu direct", "memory", "program"]
    readonly property int customPathIndex: iconStyle === "Custom" ? 1 : -1
    readonly property int keybindingsIndex: iconStyle === "Custom" ? 2 : 1
    readonly property int windowModeIndex: keybindingsIndex + 1
    readonly property int updateIndex: windowModeIndex + 1
    readonly property int treeIndex: updateIndex + 1
    readonly property int sortingIndex: updateIndex + 2
    readonly property int backgroundIndex: updateIndex + 3
    readonly property int moreSettingsIndex: backgroundIndex + 1
    readonly property int backIndex: moreSettingsIndex + 1
    readonly property int settingsCount: backIndex + 1

    Shortcuts.HyprlandBinding {
        id: activityBinding
        actionDescription: "Activity"
    }

    property PluginSettings pluginSettings: PluginSettings {}

    Connections {
        target: root.pluginSettings
        function onMissingChanged() {
            if (root.opened && root.page === "main" && root.pluginSettings.missing && !root.pluginSettings.creationDismissed)
                root.openPluginSettings();
        }
    }

    FileView {
        id: themeColorsFile
        path: Commons.Color.currentThemePath + "/colors.toml"
        onLoaded: {
            var yellow = text().match(/^\s*(?:yellow|color3)\s*=\s*["']?(#[0-9A-Fa-f]{6})/m);
            if (yellow)
                root.shortcutColor = yellow[1];
            else
                console.warn("btop: theme colors.toml has no yellow color");
        }
    }

    Connections {
        target: Commons.Color
        function onShellValuesChanged() {
            themeColorsFile.reload();
        }
    }

    function shortcutHint(key) {
        return "<font color=\"" + shortcutColor + "\">[" + key + "]</font>";
    }

    function intSetting(name, fallback, minimum, maximum) {
        var value = parseInt(String(setting(name, fallback)), 10);
        if (!isFinite(value))
            value = fallback;
        return Math.max(minimum, Math.min(maximum, value));
    }

    function padLeft(value, width) {
        var text = String(value);
        while (text.length < width)
            text = " " + text;
        return text;
    }

    function padRight(value, width) {
        var text = String(value);
        while (text.length < width)
            text += " ";
        return text;
    }

    function metricPrefix(label) {
        var longest = gpus.length > 1 ? ("GPU" + (gpus.length - 1)).length : 3;
        return padRight(label + ":", Math.max(3, longest) + 2);
    }

    function percentage(value) {
        return typeof value === "number" && value >= 0 ? padLeft(Math.round(value), 3) + "%" : "  --";
    }

    function temperature(value) {
        return typeof value === "number" && isFinite(value) ? padLeft(Math.round(value), 3) + "°C" : padLeft("--", 3);
    }

    function gpuRows() {
        var usageWidth = 4;
        var temperatureWidth = 5;
        var rows = gpus.map(function (gpu, index) {
            var memoryLabel = gpu.memoryKind === "shared" ? "shared GPU" : gpu.memoryKind === "dedicated" ? "VRAM" : "GPU memory";
            var usage = percentage(gpu.usage);
            var heat = temperature(gpu.temperature);
            usageWidth = Math.max(usageWidth, usage.length);
            temperatureWidth = Math.max(temperatureWidth, heat.length);
            return {
                prefix: metricPrefix(gpus.length === 1 ? "GPU" : "GPU" + index),
                sleeping: gpu.status === "sleeping",
                usage: usage,
                temperature: heat,
                memory: gpu.memoryKind === "none" ? "Sys. RAM shared (w/ CPU)" : BtopHumanizer.vramText(gpu.memoryUsed, gpu.memoryTotal, memoryLabel)
            };
        });
        return rows.map(function (row) {
            return row.sleeping ? row.prefix + "asleep" : row.prefix + padRight(row.usage, usageWidth) + " • " + padRight(row.temperature, temperatureWidth) + " • " + row.memory;
        });
    }

    function localPath(url) {
        var value = String(url || "");
        if (value.indexOf("file://") === 0)
            value = value.substring(7);
        return decodeURIComponent(value);
    }

    function resolveIconPath(path) {
        var value = String(path || "").trim();
        if (value.indexOf("~/") === 0)
            value = Quickshell.env("HOME") + value.substring(1);
        if (value.indexOf("file://") === 0)
            return value;
        if (value.indexOf("/") === 0) {
            var parts = value.split("/");
            for (var i = 0; i < parts.length; i++)
                parts[i] = encodeURIComponent(parts[i]);
            return "file://" + parts.join("/");
        }
        return "";
    }

    function launchWhenConfigReady(action) {
        if (!activity)
            return;
        activity.checkConfig();
        if (!activity.configExists) {
            pendingLaunch = action;
            configSynced = false;
            syncBtopConfig();
            return;
        }
        pendingLaunch = "";
        if (action === "help")
            execBtopHelp();
        else if (action === "toggle")
            execToggle();
        else
            execBtop();
    }

    function execBtop() {
        Quickshell.execDetached(["bash", openScript, windowMode, activity.configPath]);
    }

    function execToggle() {
        Quickshell.execDetached(["bash", toggleScript, windowMode, activity.configPath]);
    }

    function execBtopHelp() {
        if (!activity)
            return;
        Quickshell.execDetached(["bash", helpScript, windowMode, activity.configPath]);
    }

    function launchBtop() {
        launchWhenConfigReady("btop");
    }

    function launchBtopHelp() {
        close();
        launchWhenConfigReady("help");
    }

    function launchKeybindings() {
        close();
        Quickshell.execDetached(["bash", keybindingsScript]);
    }

    function openPluginSettings() {
        if (pluginSettings.missing) {
            creationIndex = 0;
            page = "createSettings";
        } else {
            pluginSettings.run("edit");
        }
    }

    function answerSettingsCreation(accepted) {
        if (pluginSettings.busy)
            return;
        pluginSettings.creationDismissed = true;
        if (accepted)
            pluginSettings.run("create");
        showSettings();
        settingsIndex = moreSettingsIndex;
    }

    function showSettings() {
        page = "settings";
        settingsIndex = 0;
        customIconDraft = customIconPath;
        customIconError = "";
        updateDraft = String(updateMs);
        updateEditing = false;
        activityBinding.refresh();
    }

    function showMain() {
        page = "main";
        mainIndex = 0;
    }

    function persistPluginSetting(name, value) {
        var values = {};
        values[name] = value;
        persistPluginSettings(values);
    }

    function persistPluginSettings(values) {
        if (!bar || !bar.shell || typeof bar.shell.updateEntryInline !== "function")
            return;
        var entry = {
            id: moduleName
        };
        for (var key in settings)
            if (key !== "id")
                entry[key] = settings[key];
        for (var name in values)
            entry[name] = values[name];
        settings = entry;
        bar.shell.updateEntryInline(moduleName, entry);
    }

    function applyUpdateValue(value) {
        var parsed = UpdateInterval.parse(value);
        if (parsed === null)
            return false;
        updateDraft = String(parsed);
        if (parsed !== updateMs)
            persistPluginSetting("updateMs", parsed);
        return true;
    }

    function startUpdateEditing() {
        if (!updateAvailable)
            return;
        updateDraft = String(updateMs);
        updateEditing = true;
        updateField.forceActiveFocus();
        updateField.selectAll();
    }

    function finishUpdateEditing(apply, restoreFocus) {
        if (!updateEditing)
            return;
        var parsed = UpdateInterval.parse(updateDraft);
        updateEditing = false;
        if (apply && parsed !== null)
            applyUpdateValue(parsed);
        else
            updateDraft = String(updateMs);
        updateField.focus = false;
        if (restoreFocus)
            keyCatcher.forceActiveFocus();
    }

    function currentUpdateDraft() {
        var parsed = UpdateInterval.parse(updateDraft);
        return parsed === null ? updateMs : parsed;
    }

    function nudgeUpdateDraft(direction) {
        updateDraft = String(UpdateInterval.nudge(currentUpdateDraft(), direction));
        updateField.selectAll();
    }

    function ladderUpdateDraft(direction) {
        updateDraft = String(UpdateInterval.ladder(currentUpdateDraft(), direction, pluginSettings.values.pollIntervals));
        updateField.selectAll();
    }

    function clickUpdateLadder(direction) {
        var next = UpdateInterval.ladder(currentUpdateDraft(), direction, pluginSettings.values.pollIntervals);
        applyUpdateValue(next);
        if (updateEditing) {
            updateField.forceActiveFocus();
            updateField.selectAll();
        }
    }

    function updateTelemetryDemand() {
        if (_telemetryService && _telemetryService !== activity)
            _telemetryService.setTelemetryDemand(root, false);
        _telemetryService = activity;
        if (_telemetryService)
            _telemetryService.setTelemetryDemand(root, telemetryWanted);
    }

    function syncBtopConfig() {
        if (!activity || configSynced || activity.configBusy)
            return;
        configSynced = true;
        if (!activity.setConfig(updateMs, procSorting, procTree, transparentBackground))
            configSynced = false;
    }

    function requestConfigSync() {
        configSynced = false;
        syncBtopConfig();
    }

    function applyWindowMode(mode) {
        var floating = mode !== "Tiled";
        var window = "class:^org[.]omarchy[.]btop-activity$";
        // Tag rules only apply when a window opens, so float it here too; Hyprland
        // restores the size the window last had while floating.
        var command = "hl.dispatch(hl.dsp.window.tag({ tag = \"" + (floating ? "+" : "-") + "floating-window\", window = \"" + window + "\" }))" + "; hl.dispatch(hl.dsp.window.float({ action = \"" + (floating ? "float" : "tile") + "\", window = \"" + window + "\" }))";
        if (floating) {
            command += "; hl.dispatch(hl.dsp.window.center({ window = \"" + window + "\" }))";
        }
        Quickshell.execDetached(["hyprctl", "eval", command]);
    }

    function saveCustomIconPath() {
        var value = customIconDraft.trim();
        if (resolveIconPath(value) === "") {
            customIconError = "Use an absolute path, ~/path, or file:// URL.";
            return;
        }
        customIconError = "";
        customIconLoadFailed = false;
        persistPluginSetting("customIconPath", value);
        customIconField.focus = false;
        keyCatcher.forceActiveFocus();
    }

    function nextChoice(choices, current, direction) {
        var index = choices.indexOf(current);
        if (index < 0)
            return direction > 0 ? choices[0] : choices[choices.length - 1];
        return choices[(index + direction + choices.length) % choices.length];
    }

    function cycleSetting(index, direction) {
        if (index === 0) {
            persistPluginSetting("iconStyle", nextChoice(["Meters", "CPU", "Pulse", "Custom"], iconStyle, direction));
            return;
        }
        if (index === windowModeIndex) {
            var mode = nextChoice(["Floating", "Tiled"], windowMode, direction);
            applyWindowMode(mode);
            persistPluginSetting("windowMode", mode);
            return;
        }
        if (index === backgroundIndex) {
            persistPluginSetting("transparentBackground", !transparentBackground);
            return;
        }
        if (!activity || activity.configBusy)
            return;
        if (index === updateIndex) {
            if (!updateAvailable)
                return;
            applyUpdateValue(UpdateInterval.ladder(updateMs, direction, pluginSettings.values.pollIntervals));
        } else if (index === sortingIndex) {
            persistPluginSetting("procSorting", nextChoice(sortingChoices, procSorting, direction));
        } else if (index === treeIndex) {
            persistPluginSetting("procTree", !procTree);
        }
    }

    function moveCursor(dx, dy) {
        if (page === "createSettings") {
            if (dx !== 0 || dy !== 0)
                creationIndex = 1 - creationIndex;
            return;
        }
        if (page === "main") {
            if (dy !== 0)
                mainIndex = (mainIndex + dy + 3) % 3;
            if (dx > 0 && mainIndex === 1)
                showSettings();
            return;
        }
        if (dy !== 0)
            settingsIndex = (settingsIndex + dy + settingsCount) % settingsCount;
        if (dx < 0 && settingsIndex === backIndex) {
            showMain();
            return;
        }
        if (dx !== 0 && settingsIndex !== customPathIndex && settingsIndex !== keybindingsIndex && settingsIndex < moreSettingsIndex)
            cycleSetting(settingsIndex, dx > 0 ? 1 : -1);
    }

    function activateCursor() {
        if (page === "createSettings") {
            answerSettingsCreation(creationIndex === 0);
            return;
        }
        if (page === "main") {
            if (mainIndex === 0)
                launchBtop();
            else if (mainIndex === 1)
                showSettings();
            else
                launchBtopHelp();
            return;
        }
        if (settingsIndex === backIndex)
            showMain();
        else if (settingsIndex === keybindingsIndex)
            launchKeybindings();
        else if (settingsIndex === moreSettingsIndex)
            openPluginSettings();
        else if (settingsIndex === customPathIndex)
            customIconField.forceActiveFocus();
        else if (settingsIndex === updateIndex)
            startUpdateEditing();
        else
            cycleSetting(settingsIndex, 1);
    }

    function closeOrBack() {
        if (page === "createSettings")
            answerSettingsCreation(false);
        else if (page === "settings")
            showMain();
        else
            close();
    }

    function sortingLabel(value) {
        if (value === "cpu lazy")
            return "CPU (lazy)";
        if (value === "cpu direct")
            return "CPU (direct)";
        if (value === "memory")
            return "Memory";
        if (value === "program")
            return "Program";
        return value;
    }

    onCustomIconPathChanged: if (!customIconField.activeFocus)
        customIconDraft = customIconPath
    onUpdateMsChanged: {
        if (!updateEditing)
            updateDraft = String(updateMs);
        requestConfigSync();
    }
    onProcSortingChanged: requestConfigSync()
    onProcTreeChanged: requestConfigSync()
    onTransparentBackgroundChanged: requestConfigSync()
    onTelemetryWantedChanged: updateTelemetryDemand()
    onActivityChanged: {
        requestConfigSync();
        updateTelemetryDemand();
    }

    Connections {
        target: root.activity
        function onConfigBusyChanged() {
            Qt.callLater(root.syncBtopConfig);
        }
        function onConfigEdited(values) {
            // A choice made in the panel meanwhile is newer.
            if (root.configSynced)
                root.persistPluginSettings(values);
        }
        function onConfigExistsChanged() {
            // Seed a deleted config now, so the bare shortcut keeps working.
            if (root.activity && !root.activity.configExists)
                root.requestConfigSync();
            else if (root.pendingLaunch !== "" && root.activity)
                root.launchWhenConfigReady(root.pendingLaunch);
        }
    }
    Component.onCompleted: {
        Qt.callLater(root.syncBtopConfig);
        updateTelemetryDemand();
    }
    Component.onDestruction: {
        if (_telemetryService)
            _telemetryService.setTelemetryDemand(root, false);
    }
    onOpenedChanged: {
        if (opened) {
            showMain();
            if (pluginSettings.missing && !pluginSettings.creationDismissed)
                openPluginSettings();
            Qt.callLater(function () {
                keyCatcher.forceActiveFocus();
            });
        } else if (updateEditing) {
            finishUpdateEditing(true, false);
        }
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    component BtopIcon: Components.SelectedIcon {
        iconSize: Style.space(14)
        glyphSize: Style.font.icon

        iconStyle: root.iconStyle
        customIconUrl: root.customIconUrl
        customIconInvalid: root.customIconInvalid
        cpuUsage: root.activity ? root.activity.cpuUsage : 0
        memoryUsage: root.activity ? root.activity.memoryUsage : 0
        foreground: root.foreground
        fontFamily: root.fontFamily
    }

    Component {
        id: btopIconComponent
        BtopIcon {}
    }

    // The one source of the custom icon's load state: the icons that draw it
    // come and go with the bar's invalid mark and the menu.
    Image {
        visible: false
        source: root.iconStyle === "Custom" ? root.customIconUrl : ""
        sourceSize.width: 32
        sourceSize.height: 32
        onSourceChanged: root.customIconLoadFailed = false
        onStatusChanged: {
            if (status === Image.Error)
                root.customIconLoadFailed = true;
            else if (status === Image.Ready)
                root.customIconLoadFailed = false;
        }
    }

    BarIconButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        active: root.opened
        // Glyphs go through the host's text path: it measures ink at high
        // resolution, while a Text inside iconComponent gets whole-pixel bounds
        // that overshoot and shrink the icon below its neighbours.
        text: root.customIconInvalid ? IconGlyph.invalid : IconGlyph.forStyle(root.iconStyle)
        fontFamily: root.fontFamily
        iconComponent: text === "" ? btopIconComponent : null
        onPressed: function (buttonCode) {
            hoverTooltip.dismiss();
            if (buttonCode === Qt.LeftButton) {
                root.close();
                root.launchWhenConfigReady(root.leftClick === "toggle" ? "toggle" : "btop");
            } else if (buttonCode === Qt.RightButton) {
                root.toggle();
            }
        }
    }

    Components.ActivityTooltip {
        id: hoverTooltip
        anchorItem: button
        bar: root.bar
        fontFamily: root.fontFamily
        metrics: root.tooltipMetrics
        hovered: button.tooltipHovered && !root.opened && !(root.bar && root.bar.activePopout)
    }

    KeyboardPanel {
        id: popup
        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        focusTarget: keyCatcher
        contentWidth: popup.fittedContentWidth(root.page === "createSettings" ? Math.max(Style.space(340), Math.ceil(creationMessage.implicitWidth) + popup.padding * 2 + Border.left(popup.borderSpec) + Border.right(popup.borderSpec)) : root.menuWidth)
        contentHeight: popup.fittedContentHeight(content.implicitHeight)

        PanelKeyCatcher {
            id: keyCatcher
            anchors.fill: parent
            blocked: customIconField.activeFocus || updateField.activeFocus
            onMoveRequested: function (dx, dy) {
                root.moveCursor(dx, dy);
            }
            onActivateRequested: root.activateCursor()
            onCloseRequested: root.closeOrBack()
            onTabRequested: function (direction) {
                if (root.page === "createSettings")
                    root.moveCursor(direction, 0);
                else
                    root.switchPanel(direction);
            }
            onTextKey: function (text) {
                var key = text.toLowerCase();
                if (root.page === "createSettings") {
                    if (key === "y" || key === "n")
                        root.answerSettingsCreation(key === "y");
                    return;
                }
                if (key === "b")
                    root.launchBtop();
                else if (key === "s")
                    root.showSettings();
                else if (key === "?")
                    root.launchBtopHelp();
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: function (eventPoint) {
                    if (!root.updateEditing)
                        return;
                    var point = updateRow.mapFromItem(keyCatcher, eventPoint.position.x, eventPoint.position.y);
                    if (!updateRow.contains(point))
                        root.finishUpdateEditing(true, true);
                }
            }

            Column {
                id: content
                width: parent.width
                spacing: Style.space(10)

                RowLayout {
                    width: parent.width
                    spacing: Style.space(14)

                    BtopIcon {
                        iconSize: Style.space(32)
                        glyphSize: iconSize
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Style.space(2)

                        Text {
                            width: parent.width
                            text: root.page === "main" ? "btop" : "btop activity settings"
                            textFormat: Text.PlainText
                            color: root.foreground
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.title
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            visible: root.page !== "createSettings"
                            text: (root.page === "main" ? "CPU " + root.percentage(root.activity ? root.activity.cpuUsage : null) + " · RAM " + root.percentage(root.activity ? root.activity.memoryUsage : null) + " · " + root.gpuSummary : "Changes apply to running sessions").toUpperCase()
                            textFormat: Text.PlainText
                            color: root.dim
                            font.family: root.fontFamily
                            font.pixelSize: Style.fontPx(0.75)
                            font.bold: true
                            font.letterSpacing: 1
                            elide: Text.ElideRight
                        }
                    }
                }

                PanelSeparator {
                    foreground: root.foreground
                }

                Column {
                    visible: root.page === "createSettings"
                    width: parent.width
                    spacing: Style.space(16)

                    Text {
                        id: creationMessage
                        width: parent.width
                        text: "Since v0.2.5, btop ships a default settings file.\n" + "Do you want to create one at\n" + root.pluginSettings.path + "\n" + "(recommended; you can always delete it later)?"
                        textFormat: Text.PlainText
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.body
                        wrapMode: Text.Wrap
                    }

                    Row {
                        anchors.left: parent.left
                        spacing: Style.space(10)

                        Repeater {
                            model: ["Yes", "No"]
                            delegate: Button {
                                required property int index
                                required property string modelData
                                text: modelData
                                bordered: true
                                hasCursor: root.creationIndex === index
                                enabled: !root.pluginSettings.busy
                                foreground: root.foreground
                                fontFamily: root.fontFamily
                                onHovered: function (hovered) {
                                    if (hovered)
                                        root.creationIndex = index;
                                }
                                onClicked: root.answerSettingsCreation(index === 0)
                            }
                        }
                    }
                }

                Column {
                    visible: root.page === "main"
                    width: parent.width
                    spacing: Style.spacing.xs

                    MenuRow {
                        label: "start " + root.shortcutHint("b") + "top"
                        selectedIcon: true
                        navigationIndex: 0
                        onClicked: root.launchBtop()
                    }

                    MenuRow {
                        label: root.shortcutHint("s") + "ettings"
                        iconText: ""
                        value: "›"
                        navigationIndex: 1
                        onClicked: root.showSettings()
                    }

                    PanelSeparator {
                        foreground: root.foreground
                    }

                    MenuRow {
                        label: root.shortcutHint("?") + " help"
                        navigationIndex: 2
                        onClicked: root.launchBtopHelp()
                    }
                }

                Column {
                    visible: root.page === "settings"
                    width: parent.width
                    spacing: Style.spacing.xs

                    PanelSectionHeader {
                        text: "PLUGIN"
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                    }

                    MenuRow {
                        label: "Tray icon"
                        value: root.iconStyle
                        navigationIndex: 0
                        onClicked: root.cycleSetting(0, 1)
                    }

                    Column {
                        visible: root.iconStyle === "Custom"
                        width: parent.width
                        spacing: Style.space(4)

                        RowLayout {
                            width: parent.width
                            spacing: Style.space(6)

                            TextField {
                                id: customIconField
                                Layout.fillWidth: true
                                text: root.customIconDraft
                                placeholderText: "/path/to/icon.svg"
                                foreground: root.foreground
                                font.family: root.fontFamily
                                hasCursor: !activeFocus && root.settingsIndex === root.customPathIndex
                                onTextChanged: root.customIconDraft = text
                                onHoveredChanged: if (hovered)
                                    root.settingsIndex = root.customPathIndex
                                onAccepted: root.saveCustomIconPath()
                                Keys.onPressed: function (event) {
                                    if (event.key === Qt.Key_Escape) {
                                        focus = false;
                                        keyCatcher.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                }
                            }

                            Button {
                                text: "Save"
                                bordered: true
                                foreground: root.foreground
                                fontFamily: root.fontFamily
                                enabled: root.customIconDraft.trim() !== ""
                                onClicked: root.saveCustomIconPath()
                            }
                        }

                        Text {
                            visible: root.customIconError !== "" || root.customIconLoadFailed
                            width: parent.width
                            text: root.customIconError !== "" ? root.customIconError : "The custom icon could not be loaded."
                            color: root.foreground
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.caption
                            wrapMode: Text.WordWrap
                        }
                    }

                    MenuRow {
                        label: "Keybindings"
                        value: activityBinding.label
                        navigationIndex: root.keybindingsIndex
                        onClicked: root.launchKeybindings()
                    }

                    MenuRow {
                        label: "Hyprland window mode"
                        value: root.windowMode
                        navigationIndex: root.windowModeIndex
                        onClicked: root.cycleSetting(root.windowModeIndex, 1)
                    }

                    PanelSeparator {
                        foreground: root.foreground
                    }

                    PanelSectionHeader {
                        text: "BTOP"
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                    }

                    CursorSurface {
                        id: updateRow
                        width: parent.width
                        implicitHeight: root.menuRowHeight
                        foreground: root.foreground
                        opacity: root.updateAvailable ? 1 : 0.55
                        hasCursor: root.settingsIndex === root.updateIndex

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.updateAvailable
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.settingsIndex = root.updateIndex
                            onClicked: root.startUpdateEditing()
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Style.spacing.rowPaddingX
                            anchors.rightMargin: Style.spacing.rowPaddingX
                            spacing: Style.space(6)

                            Text {
                                text: "Update interval"
                                color: root.foreground
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.body
                                font.bold: updateRow.hasCursor
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Column {
                                id: updateArrows
                                Layout.preferredHeight: Style.space(24)
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 0

                                PanelActionButton {
                                    iconText: "󰅃"
                                    tooltipText: "Next preset"
                                    foreground: root.foreground
                                    fontFamily: root.fontFamily
                                    fontSize: Style.font.icon
                                    size: Style.space(18)
                                    height: updateArrows.height / 2
                                    enabled: root.updateAvailable
                                    onHovered: function (on) {
                                        if (on)
                                            root.settingsIndex = root.updateIndex;
                                    }
                                    onClicked: root.clickUpdateLadder(1)
                                }

                                PanelActionButton {
                                    iconText: "󰅀"
                                    tooltipText: "Previous preset"
                                    foreground: root.foreground
                                    fontFamily: root.fontFamily
                                    fontSize: Style.font.icon
                                    size: Style.space(18)
                                    height: updateArrows.height / 2
                                    enabled: root.updateAvailable
                                    onHovered: function (on) {
                                        if (on)
                                            root.settingsIndex = root.updateIndex;
                                    }
                                    onClicked: root.clickUpdateLadder(-1)
                                }
                            }

                            TextField {
                                id: updateField
                                Layout.preferredWidth: Style.space(82)
                                Layout.preferredHeight: Style.spacing.controlHeight
                                Layout.alignment: Qt.AlignVCenter
                                verticalPadding: Style.spacing.sm
                                text: root.updateDraft
                                enabled: root.updateAvailable
                                foreground: root.updateDraftInvalid ? root.urgent : root.foreground
                                accent: root.updateDraftInvalid ? root.urgent : Commons.Color.accent
                                font.family: root.fontFamily
                                horizontalAlignment: Qt.AlignHCenter
                                inputMethodHints: Qt.ImhDigitsOnly
                                hasCursor: !activeFocus && updateRow.hasCursor
                                onTextChanged: root.updateDraft = text
                                onHoveredChanged: if (hovered)
                                    root.settingsIndex = root.updateIndex
                                onActiveFocusChanged: {
                                    if (activeFocus && !root.updateEditing) {
                                        root.updateDraft = String(root.updateMs);
                                        root.updateEditing = true;
                                        selectAll();
                                    } else if (!activeFocus && root.updateEditing) {
                                        root.finishUpdateEditing(true, false);
                                    }
                                }
                                Keys.priority: Keys.BeforeItem
                                Keys.onPressed: function (event) {
                                    var text = String(event.text || "").toLowerCase();
                                    if (event.key === Qt.Key_Escape || text === "q") {
                                        root.finishUpdateEditing(false, true);
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        root.finishUpdateEditing(true, true);
                                    } else if (event.key === Qt.Key_Left || text === "h") {
                                        root.nudgeUpdateDraft(-1);
                                    } else if (event.key === Qt.Key_Right || text === "l") {
                                        root.nudgeUpdateDraft(1);
                                    } else if (event.key === Qt.Key_Up || text === "k") {
                                        root.ladderUpdateDraft(1);
                                    } else if (event.key === Qt.Key_Down || text === "j") {
                                        root.ladderUpdateDraft(-1);
                                    } else {
                                        return;
                                    }
                                    event.accepted = true;
                                }
                            }

                            Text {
                                text: "ms"
                                color: root.dim
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.bodySmall
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                    }

                    Text {
                        visible: root.updateDraftInvalid
                        width: parent.width
                        text: "Use a whole number from " + UpdateInterval.minimum + " to " + UpdateInterval.maximum + " ms."
                        color: root.urgent
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        wrapMode: Text.WordWrap
                    }

                    MenuRow {
                        label: "Process tree"
                        value: root.activity && root.activity.configReady ? (root.procTree ? "On" : "Off") : "Loading…"
                        valueColor: root.activity && root.activity.configReady && root.procTree
                            ? Style.selectedStateColor(root.foreground, Commons.Color.accent) : root.dim
                        enabled: root.activity && !root.activity.configBusy
                        navigationIndex: root.treeIndex
                        onClicked: root.cycleSetting(root.treeIndex, 1)
                    }

                    MenuRow {
                        label: "Process sorting"
                        value: root.activity && root.activity.configReady ? root.sortingLabel(root.procSorting) : "Loading…"
                        enabled: root.activity && !root.activity.configBusy
                        navigationIndex: root.sortingIndex
                        onClicked: root.cycleSetting(root.sortingIndex, 1)
                    }

                    MenuRow {
                        label: "Transparent background"
                        value: root.activity && root.activity.configReady ? (root.transparentBackground ? "On" : "Off") : "Loading…"
                        valueColor: root.activity && root.activity.configReady && root.transparentBackground
                            ? Style.selectedStateColor(root.foreground, Commons.Color.accent) : root.dim
                        enabled: root.activity && !root.activity.configBusy
                        navigationIndex: root.backgroundIndex
                        onClicked: root.cycleSetting(root.backgroundIndex, 1)
                    }

                    Text {
                        visible: root.activity && root.activity.configError !== ""
                        width: parent.width
                        text: root.activity ? root.activity.configError : ""
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        visible: root.updateEditing
                        width: parent.width
                        text: "h/l or Left/Right: 1 ms; k/j or Up/Down: presets"
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        wrapMode: Text.WordWrap
                    }

                    PanelSeparator {
                        foreground: root.foreground
                    }

                    PanelSectionHeader {
                        text: "MORE PLUGIN SETTINGS"
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                    }

                    MenuRow {
                        label: "Open settings file"
                        enabled: !root.pluginSettings.busy
                        navigationIndex: root.moreSettingsIndex
                        onClicked: root.openPluginSettings()
                    }

                    Text {
                        visible: root.pluginSettings.error !== ""
                        width: parent.width
                        text: root.pluginSettings.error
                        textFormat: Text.PlainText
                        color: root.urgent
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        wrapMode: Text.WordWrap
                    }

                    PanelSeparator {
                        foreground: root.foreground
                    }

                    MenuRow {
                        label: "Back"
                        iconText: "󰅁"
                        navigationIndex: root.backIndex
                        onClicked: root.showMain()
                    }
                }
            }
        }
    }

    component MenuRow: CursorSurface {
        id: row

        property string label: ""
        property string value: ""
        property string iconText: ""
        property bool selectedIcon: false
        property color valueColor: root.dim
        required property int navigationIndex

        signal clicked

        width: parent ? parent.width : implicitWidth
        implicitHeight: root.menuRowHeight
        foreground: root.foreground
        opacity: enabled ? 1 : 0.55
        hasCursor: (root.page === "main" ? root.mainIndex : root.settingsIndex) === navigationIndex

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.spacing.rowPaddingX
            anchors.rightMargin: Style.spacing.rowPaddingX
            spacing: Style.space(10)

            Text {
                visible: row.iconText !== ""
                text: row.iconText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.icon
                Layout.alignment: Qt.AlignVCenter
            }

            BtopIcon {
                visible: row.selectedIcon
                iconSize: Style.font.icon
                glyphSize: iconSize
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: row.label
                textFormat: Text.StyledText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: row.hasCursor
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                visible: row.value !== ""
                text: row.value
                color: row.valueColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: row.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: {
                if (root.page === "main")
                    root.mainIndex = row.navigationIndex;
                else
                    root.settingsIndex = row.navigationIndex;
            }
            onPressed: if (root.updateEditing)
                root.finishUpdateEditing(true, true)
            onClicked: row.clicked()
        }
    }
}
