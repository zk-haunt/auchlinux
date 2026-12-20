import QtQuick

// SDDM's userModel for the themes in themes/ (ThemeBridge.qml fills it): a row per
// person (name, realName, icon, homeDir, needsPassword) and the one to show
// first.
ListModel {
    property int lastIndex: 0
    property string lastUser: ""
    property bool containsAllUsers: true
}
