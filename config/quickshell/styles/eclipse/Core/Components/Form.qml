import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services

// auchlinux: Eclipse's settings controls, one file (Form.SettingToggle...)
QtObject {
    component SettingRowTemplate: Item {
        id: root

        property string label: ""
        property string description: ""
        property int labelSize: Constants.sizeSm
        property bool isSubSetting: false
        // Rows without label/description are just a control container (e.g. inline selectors)
        readonly property bool isEmptyRow: label === "" && description === ""
        default property alias content: controlContainer.data

        implicitHeight: mainLayout.implicitHeight
        Layout.fillWidth: true

        RowLayout {
            id: mainLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: root.isEmptyRow ? 0 : Constants.sizeLg

            ColumnLayout {
                visible: !root.isEmptyRow
                spacing: Constants.size3Xs
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter

                Ui.ThemedText {
                    text: root.label
                    customSize: root.labelSize
                    font.weight: Font.Medium
                    color: root.enabled ? Theme.fg : Theme.muted
                }

                Ui.ThemedText {
                    text: root.description
                    customSize: Constants.sizeXs + 3
                    color: Theme.muted
                    visible: root.description !== ""
                }

            }

            Item {
                Layout.fillWidth: true
            }

            Item {
                id: controlContainer

                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }

        }
    }

    component ThemedSelect: SettingRowTemplate {
        id: root

        property alias customSize: root.labelSize
        property var model: []
        property int currentIndex: 0
        property int comboWidth: 160
        property string fallbackText: "Auto"
        property var iconMap: ({
        })
        property var textMap: ({
        })
        property bool searchable: false
        property var _filteredModel: root.model

        signal activated(int index)

        function closePopup() {
            if (internalCombo && internalCombo.popup && internalCombo.popup.visible)
                internalCombo.popup.close();

        }

        onVisibleChanged: {
            if (!visible)
                closePopup();

        }

        ComboBox {
            id: internalCombo

            function updateIndex() {
                if (root.searchable && root.model) {
                    let activeStr = root.model[root.currentIndex];
                    let idx = root._filteredModel.indexOf(activeStr);
                    internalCombo.currentIndex = Math.max(0, idx);
                } else {
                    internalCombo.currentIndex = root.currentIndex;
                }
            }

            z: 10
            opacity: root.enabled ? 1 : 0.5
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            implicitWidth: root.comboWidth
            implicitHeight: Constants.size3Xl
            model: root.searchable ? root._filteredModel : root.model
            onActivated: (index) => {
                if (root.searchable) {
                    let selectedItem = root._filteredModel[index];
                    let originalIndex = root.model.indexOf(selectedItem);
                    if (originalIndex !== -1)
                        root.activated(originalIndex);

                } else {
                    root.activated(index);
                }
            }
            Keys.onUpPressed: (event) => {
                event.accepted = true;
            }
            Keys.onDownPressed: (event) => {
                event.accepted = true;
            }
            Component.onCompleted: {
                internalCombo.updateIndex();
            }

            Connections {
                function onCurrentIndexChanged() {
                    Qt.callLater(internalCombo.updateIndex);
                }

                function onModelChanged() {
                    Qt.callLater(internalCombo.updateIndex);
                }

                function on_FilteredModelChanged() {
                    if (root.searchable)
                        Qt.callLater(internalCombo.updateIndex);

                }

                target: root
            }

            Connections {
                function onModelChanged() {
                    Qt.callLater(internalCombo.updateIndex);
                }

                target: internalCombo
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }

            indicator: Ui.SvgIcon {
                x: internalCombo.width - width - 10
                y: (internalCombo.height - height) / 2
                flat: true
                icon: "chevron-down"
                iconSize: 13
                iconColor: internalCombo.popup.visible ? Theme.accent : Theme.muted
                rotation: internalCombo.popup.visible ? 180 : 0

                Behavior on rotation {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutBack
                    }

                }

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            contentItem: RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 30
                spacing: Constants.sizeXs

                Ui.ThemedText {
                    Layout.fillWidth: true
                    text: {
                        let txt = root.searchable && root.model ? root.model[root.currentIndex] : internalCombo.displayText;
                        if (!txt)
                            return root.fallbackText;

                        if (root.textMap && typeof txt === "string" && root.textMap[txt] !== undefined)
                            return root.textMap[txt];

                        return txt.split('-').map((word) => {
                            return word.charAt(0).toUpperCase() + word.slice(1);
                        }).join('-');
                    }
                    font.weight: Font.DemiBold
                    customSize: root.customSize
                    color: internalCombo.popup.visible ? Theme.accent : Theme.fg
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter

                    Behavior on color {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

            background: Rectangle {
                color: internalCombo.down || internalCombo.hovered || internalCombo.popup.visible ? Theme.bgTertiary : Theme.bgSecondary
                radius: Constants.sizeXs
                border.width: 1
                border.color: internalCombo.popup.visible ? Theme.accent : Theme.border

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            popup: Popup {
                width: internalCombo.width
                implicitHeight: Math.min(contentItem.implicitHeight + (padding * 2), 200)
                padding: Constants.sizeXs
                onAboutToShow: {
                    if (root.searchable) {
                        popupSearchInput.text = "";
                        popupSearchInput.forceActiveFocus();
                    }
                    popupListView.updateCurrentIndex();
                }
                onClosed: {
                    if (root.searchable)
                        root._filteredModel = root.model;

                }
                transformOrigin: Item.Top

                enter: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Constants.animFast
                    }

                    NumberAnimation {
                        property: "scale"
                        from: 0.95
                        to: 1
                        duration: Constants.animNormal
                        easing.type: Easing.OutBack
                    }

                }

                exit: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 1
                        to: 0
                        duration: Constants.animFast
                    }

                    NumberAnimation {
                        property: "scale"
                        from: 1
                        to: 0.95
                        duration: Constants.animFast
                        easing.type: Easing.InCubic
                    }

                }

                contentItem: ColumnLayout {
                    spacing: Constants.sizeXs

                    TextField {
                        id: popupSearchInput

                        Layout.fillWidth: true
                        Layout.preferredHeight: Constants.size3Xl
                        leftPadding: Constants.sizeSm
                        rightPadding: Constants.sizeSm
                        visible: root.searchable
                        placeholderText: "Search..."
                        font.pixelSize: Math.round(Constants.sizeSm * SettingsService.fontScale)
                        color: Theme.fg
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        onTextEdited: {
                            if (root.searchable) {
                                let query = text.toLowerCase();
                                if (query === "")
                                    root._filteredModel = root.model;
                                else
                                    root._filteredModel = root.model.filter((item) => {
                                    return typeof item === "string" && item.toLowerCase().includes(query);
                                });
                                popupListView.currentIndex = 0;
                            }
                        }
                        Keys.onUpPressed: (event) => {
                            if (popupListView.currentIndex > 0)
                                popupListView.currentIndex--;

                            event.accepted = true;
                        }
                        Keys.onDownPressed: (event) => {
                            if (popupListView.currentIndex < popupListView.count - 1)
                                popupListView.currentIndex++;

                            event.accepted = true;
                        }
                        Keys.onReturnPressed: (event) => {
                            if (popupListView.currentIndex >= 0 && popupListView.currentIndex < root._filteredModel.length) {
                                let selectedItem = root._filteredModel[popupListView.currentIndex];
                                let originalIndex = root.model.indexOf(selectedItem);
                                if (originalIndex !== -1)
                                    root.activated(originalIndex);

                                internalCombo.popup.close();
                            }
                            event.accepted = true;
                        }

                        background: Rectangle {
                            color: Theme.bgSecondary
                            radius: Constants.sizeXs
                        }

                    }

                    ListView {
                        id: popupListView

                        function updateCurrentIndex() {
                            if (root.searchable && root._filteredModel) {
                                let activeStr = root.model[root.currentIndex];
                                let idx = root._filteredModel.indexOf(activeStr);
                                popupListView.currentIndex = idx !== -1 ? idx : 0;
                            } else {
                                popupListView.currentIndex = internalCombo.currentIndex;
                            }
                        }

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: contentHeight
                        clip: true
                        spacing: Constants.size3Xs
                        model: internalCombo.delegateModel

                        ScrollIndicator.vertical: ScrollIndicator {
                        }

                    }

                }

                background: Rectangle {
                    color: Theme.bg
                    border.width: 1
                    border.color: Theme.border
                    radius: Constants.sizeSm
                }

            }

            delegate: ItemDelegate {
                id: delegateItem

                width: ListView.view.width
                height: Constants.size3Xl

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }

                background: Rectangle {
                    anchors.fill: parent
                    radius: Constants.sizeXs
                    color: popupListView.currentIndex === index || delegateItem.hovered || delegateItem.down ? Theme.bgSecondary : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

                contentItem: RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Constants.sizeMd
                    anchors.rightMargin: Constants.sizeMd
                    spacing: Constants.sizeXs

                    Ui.ThemedText {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: {
                            if (typeof modelData !== "string")
                                return "";

                            if (root.textMap && root.textMap[modelData] !== undefined)
                                return root.textMap[modelData];

                            return modelData.split('-').map((word) => {
                                return word.charAt(0).toUpperCase() + word.slice(1);
                            }).join('-');
                        }
                        font.bold: popupListView.currentIndex === index
                        customSize: root.customSize
                        color: popupListView.currentIndex === index || delegateItem.hovered ? Theme.accent : Theme.fg
                        verticalAlignment: Text.AlignVCenter
                    }

                }

            }

        }
    }

    component SettingSegmented: SettingRowTemplate {
        id: root

        property var model: []
        property var currentValue

        signal activated(var value)

        Rectangle {
            id: controlContainer

            property real indicatorX: 0
            property real indicatorWidth: 0

            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            implicitHeight: Constants.size3Xl
            implicitWidth: row.implicitWidth
            radius: Constants.sizeXs
            color: Theme.bgTertiary
            border.width: 1
            border.color: Theme.border

            Rectangle {
                id: activeIndicator

                x: controlContainer.indicatorX
                width: controlContainer.indicatorWidth
                height: controlContainer.height
                color: "transparent"

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Constants.size3Xs
                    radius: Constants.sizeXs
                    color: Theme.bgAccent
                }

                Behavior on x {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuart
                    }

                }

                Behavior on width {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuart
                    }

                }

            }

            Row {
                id: row

                anchors.fill: parent

                Repeater {
                    model: root.model

                    delegate: Item {
                        property bool isActive: root.currentValue === modelData.value

                        width: Math.max(54, textItem.implicitWidth + 20)
                        height: controlContainer.height
                        onIsActiveChanged: {
                            if (isActive) {
                                controlContainer.indicatorX = x;
                                controlContainer.indicatorWidth = width;
                            }
                        }
                        Component.onCompleted: {
                            if (isActive) {
                                controlContainer.indicatorX = x;
                                controlContainer.indicatorWidth = width;
                            }
                        }
                        onXChanged: {
                            if (isActive)
                                controlContainer.indicatorX = x;

                        }
                        onWidthChanged: {
                            if (isActive)
                                controlContainer.indicatorWidth = width;

                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: Constants.size3Xs
                            radius: Constants.sizeXs
                            color: mouseArea.containsMouse && !isActive ? Theme.bgSecondary : "transparent"

                            Ui.ThemedText {
                                id: textItem

                                anchors.centerIn: parent
                                text: modelData.text
                                font.weight: isActive ? Font.Bold : Font.Normal
                                customSize: Constants.sizeXs + 3
                                color: isActive ? Theme.fg : (mouseArea.containsMouse ? Theme.fg : Theme.muted)

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Constants.animFast
                                    }

                                }

                            }

                            MouseArea {
                                id: mouseArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!isActive)
                                        root.activated(modelData.value);

                                }
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: Constants.animFast
                                }

                            }

                        }

                    }

                }

            }

        }
    }

    component SettingSpinBox: SettingRowTemplate {
        id: root

        property real from: 0
        property real to: 100
        property real stepSize: 1
        property real value: 0
        property real defaultValue: 1
        property string suffix: ""
        property int decimals: 0
        property bool allowOff: false
        property string offText: "Off"

        signal moved(real val)

        RowLayout {
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            spacing: Constants.sizeXs
            opacity: root.enabled ? 1 : 0.5

            // Minus Button
            Rectangle {
                width: Constants.size3Xl
                height: Constants.size3Xl
                radius: Constants.sizeXs
                color: minusArea.containsMouse ? Theme.bgSecondary : Theme.bgTertiary
                scale: minusArea.pressed ? 0.94 : 1
                border.width: 1
                border.color: minusArea.containsMouse ? Theme.accent : Theme.border

                Ui.SvgIcon {
                    anchors.centerIn: parent
                    icon: "minus"
                    iconSize: Constants.sizeMd
                    iconColor: root.value <= root.from ? Theme.muted : Theme.fg
                    flat: true
                }

                MouseArea {
                    id: minusArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        let newVal = root.value - root.stepSize;
                        if (newVal < root.from)
                            newVal = root.from;

                        root.moved(newVal);
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutQuart
                    }

                }

            }

            // Center Value Input
            Rectangle {
                Layout.preferredWidth: Math.max(58, contentRow.implicitWidth + 20)
                Layout.preferredHeight: Constants.size3Xl
                radius: Constants.sizeXs
                color: Theme.bgSecondary
                border.width: 1
                border.color: valueInput.activeFocus ? Theme.accent : Theme.border

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onClicked: valueInput.forceActiveFocus()
                }

                Row {
                    id: contentRow

                    anchors.centerIn: parent
                    spacing: Constants.size2Xs

                    TextInput {
                        id: valueInput

                        function updateDisplay() {
                            text = (root.allowOff && root.value <= 0.001) ? root.offText : root.value.toFixed(root.decimals);
                        }

                        font.family: Constants.fontFamily
                        font.bold: true
                        font.pixelSize: Math.round(Constants.sizeSm * SettingsService.fontScale)
                        color: root.allowOff && root.value <= 0.001 && !activeFocus ? Theme.muted : Theme.fg
                        selectByMouse: true
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        onActiveFocusChanged: {
                            if (activeFocus) {
                                text = root.value.toFixed(root.decimals);
                                selectAll();
                            } else {
                                updateDisplay();
                            }
                        }
                        Component.onCompleted: updateDisplay()
                        onEditingFinished: {
                            let parsed = parseFloat(text);
                            if (isNaN(parsed) || parsed < root.from || parsed > root.to)
                                parsed = root.defaultValue;

                            root.moved(parsed);
                            valueInput.focus = false;
                            updateDisplay();
                        }

                        Connections {
                            function onValueChanged() {
                                if (!valueInput.activeFocus)
                                    valueInput.updateDisplay();

                            }

                            target: root
                        }

                    }

                    Ui.ThemedText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.suffix
                        color: Theme.muted
                        customSize: Constants.sizeXs + 3
                        visible: root.suffix !== "" && (!root.allowOff || root.value > 0.001 || valueInput.activeFocus)
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            // Plus Button
            Rectangle {
                width: Constants.size3Xl
                height: Constants.size3Xl
                radius: Constants.sizeXs
                color: plusArea.containsMouse ? Theme.bgSecondary : Theme.bgTertiary
                scale: plusArea.pressed ? 0.94 : 1
                border.width: 1
                border.color: plusArea.containsMouse ? Theme.accent : Theme.border

                Ui.SvgIcon {
                    anchors.centerIn: parent
                    icon: "plus"
                    iconSize: Constants.sizeMd
                    iconColor: root.value >= root.to ? Theme.muted : Theme.fg
                    flat: true
                }

                MouseArea {
                    id: plusArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        let newVal = root.value + root.stepSize;
                        if (newVal > root.to)
                            newVal = root.to;

                        root.moved(newVal);
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutQuart
                    }

                }

            }

        }
    }

    component SettingToggle: SettingRowTemplate {
        id: root

        property alias checked: settingSwitch.checked

        signal toggled(bool checked)

        Switch {
            id: settingSwitch

            z: 10
            Layout.alignment: Qt.AlignVCenter
            opacity: root.enabled ? 1 : 0.5
            onToggled: root.toggled(checked)
            implicitWidth: Constants.size4Xl
            implicitHeight: Constants.sizeXl + 2

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }

            indicator: Rectangle {
                implicitWidth: Constants.size4Xl
                implicitHeight: Constants.sizeXl + 2
                radius: height / 2
                color: settingSwitch.checked ? Theme.accent : Theme.bgSecondary
                border.width: 1
                border.color: settingSwitch.checked ? Theme.accent : Theme.border

                Rectangle {
                    id: knob

                    x: settingSwitch.checked ? parent.width - width - 3 : 3
                    y: (parent.height - height) / 2
                    width: Constants.sizeLg
                    height: Constants.sizeLg
                    radius: width / 2
                    color: settingSwitch.checked ? Theme.white : (Theme.isDark ? Theme.muted : Theme.white)
                    scale: settingSwitch.pressed ? 0.9 : (settingSwitch.hovered ? 1.05 : 1)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Theme.shadow
                        blurMax: (Constants.size3Xs + 1) * 2
                        shadowBlur: 1
                        shadowVerticalOffset: 1
                        shadowHorizontalOffset: 0
                    }

                    Behavior on x {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutCubic
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Constants.animFast
                            easing.type: Easing.OutBack
                        }

                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

                Behavior on color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

        }
    }
}
