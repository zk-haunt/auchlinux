import QtQuick

// SDDM's sessionModel for the themes in themes/ (ThemeBridge.qml fills it): a row
// per session (name, file, type, comment, exec) and the one to show first.
ListModel {
    property int lastIndex: 0
}
