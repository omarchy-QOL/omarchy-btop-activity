import QtQuick
import Quickshell
import Quickshell.Io
import ".." as Btop

QtObject {
  id: root
  property bool requested: false
  property bool looked: false
  property int deletions: Quickshell.env("SEED_DELETIONS") | 0
  property bool edit: Quickshell.env("SEED_EDIT") === "1"
  property var taken: null
  readonly property bool blind: Quickshell.env("SEED_BLIND") === "1"

  // Keep the fixture away from the real packaged config.
  property Btop.Service service: Btop.Service {
    omarchyConfigPath: Quickshell.env("SEED_OMARCHY_CONFIG")
    Component.onCompleted: if (root.blind) configFile.watchChanges = false
  }

  property Connections edits: Connections {
    target: root.service
    function onConfigEdited(values) { root.taken = values }
  }

  // What btop does when it quits: it writes a new file over the old one.
  property Process btopQuit: Process {
    command: ["sed", "-i", "s/^proc_tree = .*/proc_tree = false/;"
      + "s/^update_ms = .*/update_ms = 4321/;"
      + "s/^theme_background = .*/theme_background = true/", root.service.configPath]
  }

  property Process remove: Process {
    command: ["rm", "--", root.service.configPath]
  }

  property Timer check: Timer {
    interval: 50
    repeat: true
    running: true
    onTriggered: {
      if (root.service.configError !== "") {
        console.error(root.service.configError)
        Qt.exit(1)
      } else if (root.service.configBusy) {
        return
      } else if (!root.requested) {
        root.requested = root.service.setConfig(1234, "memory", true, true)
      } else if (root.deletions > 0 && root.service.configExists) {
        root.deletions--
        root.remove.running = true
      } else if (root.blind && root.remove.running) {
        return
      } else if (root.blind && !root.looked) {
        root.looked = true
        root.service.checkConfig()
      } else if (!root.service.configExists) {
        if (!root.remove.running)
          root.requested = false
      } else if (root.edit) {
        root.edit = false
        root.taken = null
        root.btopQuit.running = true
      } else if (Quickshell.env("SEED_EDIT") === "1" && root.taken === null) {
        return
      } else {
        if (root.taken) console.log("taken " + JSON.stringify(root.taken))
        console.log("ok - config ready")
        Qt.quit()
      }
    }
  }
}
