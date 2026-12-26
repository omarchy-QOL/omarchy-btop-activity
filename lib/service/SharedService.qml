pragma Singleton

import QtQuick

// The plugin's one running Service, announced by itself. Omarchy hands a
// service only to widgets on its own bar, not on a replacement bar.
QtObject {
    property var instance: null
}
