import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.styles.eclipse.Core
import qs.styles.eclipse.Core.Services
import qs.styles.eclipse.Core.Components
import Quickshell
import QtQuick.Effects
import Quickshell.Io

Item {
    id: root

    property string widgetId: "dashboard"
    property bool isOpen: false
    readonly property bool _visible: contentLoader.item ? contentLoader.item._visible : false

    signal widgetOpened()
    signal widgetClosed()
    signal fullyClosed()

    onIsOpenChanged: {
        if (contentLoader.item && contentLoader.item.isOpen !== root.isOpen)
            contentLoader.item.isOpen = root.isOpen;

    }

    Loader {
        id: contentLoader

        anchors.fill: parent
        sourceComponent: sidebarComponent
        onStatusChanged: {
            if (status === Loader.Ready && item)
                item.isOpen = root.isOpen;

        }
    }

    Connections {
        function onIsOpenChanged() {
            if (contentLoader.item && root.isOpen !== contentLoader.item.isOpen)
                root.isOpen = contentLoader.item.isOpen;

        }

        function onWidgetOpened() {
            root.widgetOpened();
        }

        function onWidgetClosed() {
            root.widgetClosed();
        }

        function onFullyClosed() {
            root.fullyClosed();
        }

        target: contentLoader.item
        ignoreUnknownSignals: true
    }

    // SidebarWindow for convex mode (left side, vertical)
    Component {
        id: sidebarComponent

        Ui.SidebarWindow {
            id: sidebarWindow

            widgetId: root.widgetId
            isOpen: root.isOpen
            anchors.fill: parent
            positionAtLeft: true
            backgroundColor: Theme.bg
            preferredWidth: sideContent.implicitWidth + (Constants.sizeLg * 2) + 8
            contentHeight: sideContent.implicitHeight

            Flickable {
                id: sideFlickable

                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitWidth: sideContent.implicitWidth
                implicitHeight: sideContent.implicitHeight
                contentWidth: width
                contentHeight: sideContent.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                DashboardContent {
                    id: sideContent

                    width: sideFlickable.width
                    widget: sidebarWindow
                    isVertical: true
                }

                ScrollIndicator.vertical: ScrollIndicator {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    visible: sideFlickable.contentHeight > sideFlickable.height
                }

            }

        }

    }

    Binding on isOpen {
        value: AppState.isWidgetOpen(root.widgetId)
    }


    component DashboardContent: GridLayout {
        id: root

        property var widget
        property bool isVertical: false

        columns: isVertical ? 1 : 2
        rows: isVertical ? 2 : 1
        rowSpacing: isVertical ? Constants.sizeLg : Constants.sizeMd
        columnSpacing: Constants.sizeMd
        implicitWidth: isVertical ? 440 : (leftCol.implicitWidth + rightCol.implicitWidth + columnSpacing)
        implicitHeight: isVertical ? (leftCol.implicitHeight + rightCol.implicitHeight + rowSpacing) : Math.max(leftCol.implicitHeight, rightCol.implicitHeight)

        ColumnLayout {
            id: leftCol

            spacing: root.isVertical ? Constants.sizeLg : Constants.sizeMd
            Layout.fillWidth: true
            Layout.preferredWidth: root.isVertical ? -1 : githubWidget.implicitWidth
            Layout.fillHeight: !root.isVertical
            implicitWidth: githubWidget.implicitWidth
            implicitHeight: githubWidget.implicitHeight

            GithubWidget {
                id: githubWidget

                Layout.fillWidth: true
                Layout.fillHeight: !root.isVertical
            }

        }

        ColumnLayout {
            id: rightCol

            readonly property real contentColWidth: Math.max(githubContributionsWidget.implicitWidth, updatesCard.implicitWidth, quoteWidget.implicitWidth)

            Layout.alignment: Qt.AlignTop
            spacing: root.isVertical ? Constants.sizeLg : Constants.sizeMd
            Layout.fillWidth: true
            Layout.preferredWidth: root.isVertical ? -1 : contentColWidth
            Layout.fillHeight: !root.isVertical
            implicitWidth: contentColWidth
            implicitHeight: githubContributionsWidget.implicitHeight + updatesCard.implicitHeight + quoteWidget.implicitHeight + spacing * 2

            GithubContributionsWidget {
                id: githubContributionsWidget

                Layout.fillWidth: true
                Layout.fillHeight: false
            }

            UpdatesCard {
                id: updatesCard

                widget: root.widget
                Layout.fillWidth: true
                Layout.fillHeight: false
            }

            QuoteWidget {
                id: quoteWidget

                Layout.fillWidth: true
                Layout.fillHeight: !root.isVertical
            }

        }
    }

    component QuoteWidget: Item {
        id: root

        implicitHeight: mainLayout.implicitHeight
        implicitWidth: 350
        Layout.fillWidth: true
        state: "visible"
        states: [
            State {
                name: "visible"

                PropertyChanges {
                    target: mainLayout
                    opacity: 1
                }

            },
            State {
                name: "hidden"

                PropertyChanges {
                    target: mainLayout
                    opacity: 0
                }

            }
        ]
        transitions: [
            Transition {
                from: "visible"
                to: "hidden"

                NumberAnimation {
                    property: "opacity"
                    duration: Constants.animFast
                }

            },
            Transition {
                from: "hidden"
                to: "visible"

                NumberAnimation {
                    property: "opacity"
                    duration: Constants.animNormal
                    easing.type: Easing.OutQuad
                }

            }
        ]

        Timer {
            id: cycleTimer

            interval: Constants.animFast
            repeat: false
            onTriggered: {
                QuoteService.generateRandomQuote();
                root.state = "visible";
            }
        }

        Ui.ThemedText {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: -Constants.sizeXs
            text: "“"
            customSize: Constants.size4Xl * 1.5
            font.family: Constants.fontFamily
            font.bold: true
            color: Theme.bgSecondary
        }

        MouseArea {
            id: clickArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.state === "visible") {
                    root.state = "hidden";
                    cycleTimer.start();
                }
            }
        }

        ColumnLayout {
            id: mainLayout

            anchors.fill: parent
            spacing: Constants.sizeXs

            TypewriterText {
                text: "“" + QuoteService.currentQuote.text + "”"
                customSize: Constants.sizeSm + 1
                font.family: Constants.fontFamily
                font.italic: true
                color: Theme.fg
                opacity: clickArea.containsMouse ? 1 : 0.85
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                lineHeight: 1.2
                typeInterval: 20

                Behavior on opacity {
                    NumberAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeXs

                Item {
                    Layout.fillWidth: true
                }

                Ui.Divider {
                    implicitWidth: Constants.sizeSm
                    Layout.fillWidth: false
                }

                TypewriterText {
                    text: QuoteService.currentQuote.author
                    customSize: Constants.sizeXs + 2
                    color: Theme.muted
                    Layout.alignment: Qt.AlignVCenter
                    typeInterval: 40

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Constants.animFast
                        }

                    }

                }

            }

        }
    }

    component TypewriterText: Item {
        id: rootItem

        property string text: ""
        property int customSize: Constants.sizeSm
        property font font
        property color color: Theme.fg
        property int elide: Text.ElideRight
        property int wrapMode: Text.NoWrap
        property int horizontalAlignment: Text.AlignLeft
        property real lineHeight: 1
        property int typeInterval: 30
        property int _charCount: text.length
        property string _prevText: ""

        implicitWidth: hiddenText.implicitWidth
        implicitHeight: hiddenText.implicitHeight
        onTextChanged: {
            if (text === _prevText)
                return ;

            _prevText = text;
            _charCount = 0;
            typeTimer.restart();
        }

        Timer {
            id: typeTimer

            interval: rootItem.typeInterval
            repeat: true
            running: rootItem._charCount < rootItem.text.length
            onTriggered: {
                rootItem._charCount++;
            }
        }

        Ui.ThemedText {
            id: hiddenText

            width: rootItem.width
            text: rootItem.text
            customSize: rootItem.customSize
            font.weight: rootItem.font.weight
            font.bold: rootItem.font.bold
            font.italic: rootItem.font.italic
            font.family: Constants.fontFamily
            wrapMode: rootItem.wrapMode
            horizontalAlignment: rootItem.horizontalAlignment
            lineHeight: rootItem.lineHeight
            visible: false
        }

        Ui.ThemedText {
            id: mainText

            anchors.fill: parent
            text: rootItem.text.substring(0, rootItem._charCount)
            customSize: rootItem.customSize
            font.weight: rootItem.font.weight
            font.bold: rootItem.font.bold
            font.italic: rootItem.font.italic
            font.family: Constants.fontFamily
            color: rootItem.color
            elide: rootItem.elide
            wrapMode: rootItem.wrapMode
            horizontalAlignment: rootItem.horizontalAlignment
            lineHeight: rootItem.lineHeight
        }
    }

    component GithubContributionsWidget: Ui.Card {
        id: root

        property string username: GithubService.username
        property var contributionData: GithubService.contributionData
        readonly property int cellCount: root.contributionData.length > 0 ? root.contributionData.length : 364
        readonly property int columnCount: Math.max(1, Math.ceil(cellCount / 7))
        readonly property real cellSize: 11
        readonly property real cellSpacing: 3
        readonly property real gridContentWidth: columnCount * cellSize + Math.max(0, columnCount - 1) * cellSpacing
        readonly property real gridContentHeight: 7 * cellSize + 6 * cellSpacing

        function scrollToLatest() {
            if (flickable && flickable.contentWidth > flickable.width)
                flickable.contentX = flickable.contentWidth - flickable.width;

        }

        clip: true
        contentPadding: Constants.sizeMd
        implicitWidth: 420
        implicitHeight: Math.round(headerRow.implicitHeight + mainCol.spacing + gridContentHeight + root.contentPadding * 2)
        onContributionDataChanged: Qt.callLater(scrollToLatest)

        ColumnLayout {
            id: mainCol

            anchors.fill: parent
            spacing: Constants.sizeSm

            RowLayout {
                id: headerRow

                Layout.fillWidth: true

                Ui.SvgIcon {
                    icon: "github"
                    iconSize: Constants.sizeLg
                    iconColor: Theme.fg
                    flat: true
                }

                Ui.ThemedText {
                    text: "Contributions"
                    font.bold: true
                    color: Theme.fg
                    customSize: Constants.sizeMd
                }

                Item {
                    Layout.fillWidth: true
                }

                Ui.ThemedText {
                    text: root.username
                    color: Theme.muted
                    customSize: Constants.sizeXs + 2
                    visible: root.username !== ""
                }

            }

            Item {
                id: scrollContainer

                Layout.fillWidth: true
                implicitHeight: root.gridContentHeight
                clip: true

                Flickable {
                    id: flickable

                    anchors.fill: parent
                    contentWidth: grid.implicitWidth
                    contentHeight: root.gridContentHeight
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    clip: true
                    interactive: true
                    onWidthChanged: root.scrollToLatest()

                    WheelHandler {
                        onWheel: (event) => {
                            let delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                            flickable.contentX = Math.max(0, Math.min(flickable.contentWidth - flickable.width, flickable.contentX - delta));
                        }
                    }

                    GridLayout {
                        id: grid

                        rows: 7
                        flow: GridLayout.TopToBottom
                        columnSpacing: root.cellSpacing
                        rowSpacing: root.cellSpacing
                        implicitWidth: root.gridContentWidth
                        implicitHeight: root.gridContentHeight

                        Repeater {
                            model: root.contributionData.length > 0 ? root.contributionData : 364

                            Rectangle {
                                property int level: typeof modelData === "number" ? 0 : (modelData.level !== undefined ? modelData.level : 0)

                                width: root.cellSize
                                height: root.cellSize
                                implicitWidth: root.cellSize
                                implicitHeight: root.cellSize
                                radius: Constants.size3Xs
                                color: {
                                    if (root.contributionData.length === 0)
                                        return Theme.bgSecondary;

                                    switch (level) {
                                    case 0:
                                        return Theme.bgSecondary;
                                    case 1:
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35);
                                    case 2:
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6);
                                    case 3:
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.85);
                                    case 4:
                                        return Theme.accent;
                                    default:
                                        return Theme.bgSecondary;
                                    }
                                }
                            }

                        }

                    }

                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Constants.size2Xl
                    visible: flickable.contentX > 4

                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: Theme.bgSecondary
                        }

                        GradientStop {
                            position: 1
                            color: "transparent"
                        }

                    }

                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Constants.size2Xl
                    visible: flickable.contentX < (flickable.contentWidth - flickable.width - 4)

                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "transparent"
                        }

                        GradientStop {
                            position: 1
                            color: Theme.bgSecondary
                        }

                    }

                }

            }

        }
    }

    component UpdatesCard: Ui.Card {
        id: root

        property var widget: null
        readonly property string pacmanUpdates: UpdateService.pacmanUpdatesCount
        readonly property string aurUpdates: UpdateService.aurUpdatesCount
        property bool hasUpdates: (parseInt(pacmanUpdates) > 0 || parseInt(aurUpdates) > 0)
        readonly property bool isChecking: UpdateService.isCheckingUpdates
        readonly property bool isUpdating: UpdateService.isSystemUpdating

        // auchlinux: the package manager is out (it ran everything through an
        // AUR helper); the desktop's own upgrade runs instead, in a terminal.
        function runUpdate() {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/hypr/scripts/system/updates.sh", "upgrade"]);
        }

        contentPadding: Constants.sizeMd
        implicitHeight: contentCol.implicitHeight + root.contentPadding * 2

        ColumnLayout {
            id: contentCol

            anchors.fill: parent
            spacing: Constants.sizeXs

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeSm

                Ui.ThemedText {
                    text: "System Updates"
                    customSize: Constants.sizeMd
                    font.bold: true
                    color: Theme.fg
                }

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    visible: root.hasUpdates && !root.isUpdating && !root.isChecking
                    color: Theme.bgSecondary
                    radius: height / 2
                    implicitWidth: updateCountText.implicitWidth + 12
                    implicitHeight: Constants.sizeLg + 2

                    Ui.ThemedText {
                        id: updateCountText

                        anchors.centerIn: parent
                        text: {
                            let total = (parseInt(root.pacmanUpdates) || 0) + (parseInt(root.aurUpdates) || 0);
                            return total + " NEW";
                        }
                        customSize: Constants.sizeXs + 1
                        font.bold: true
                        color: Theme.accent
                    }

                }

            }

            Ui.Divider {
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd

                RowLayout {
                    spacing: Constants.sizeSm
                    Layout.fillWidth: true

                    Ui.SvgIcon {
                        id: statusIcon

                        icon: {
                            if (root.isUpdating || root.isChecking)
                                return "reload";

                            return root.hasUpdates ? "update" : "check";
                        }
                        flat: true
                        iconColor: {
                            if (root.isUpdating)
                                return Theme.accent;

                            if (root.isChecking)
                                return Theme.muted;

                            return Theme.accent;
                        }

                        RotationAnimation on rotation {
                            from: 0
                            to: 360
                            duration: Constants.animExpressive * 2
                            loops: Animation.Infinite
                            running: (root.isUpdating || root.isChecking) && Constants.durationFactor > 0
                            onRunningChanged: {
                                if (!running)
                                    statusIcon.rotation = 0;

                            }
                        }

                    }

                    ColumnLayout {
                        spacing: Constants.size3Xs
                        Layout.fillWidth: true

                        Ui.ThemedText {
                            text: {
                                if (root.isUpdating)
                                    return "Updating system...";

                                if (root.isChecking)
                                    return "Checking updates...";

                                if (root.pacmanUpdates === "..." || root.aurUpdates === "...")
                                    return "Checking updates...";

                                let total = (parseInt(root.pacmanUpdates) || 0) + (parseInt(root.aurUpdates) || 0);
                                return total > 0 ? total + " packages pending" : "System up to date";
                            }
                            font.bold: true
                            color: Theme.fg
                        }

                        Ui.ThemedText {
                            text: {
                                if (root.isUpdating || root.isChecking || root.pacmanUpdates === "...")
                                    return "Please wait";

                                let total = (parseInt(root.pacmanUpdates) || 0) + (parseInt(root.aurUpdates) || 0);
                                if (total > 0)
                                    return "Pacman: " + root.pacmanUpdates + " | AUR: " + root.aurUpdates;

                                return "All packages are currently up to date";
                            }
                            customSize: Constants.sizeXs + 1
                            color: Theme.muted
                        }

                    }

                }

                Item {
                    Layout.fillWidth: true
                }

                Ui.ThemedButton {
                    id: updateButton

                    text: root.hasUpdates && !root.isUpdating ? "Update" : "Check"
                    onClicked: {
                        if (root.hasUpdates && !root.isUpdating)
                            root.runUpdate();
                        else
                            UpdateService.checkUpdates();
                    }

                    SequentialAnimation on scale {
                        running: (root.widget ? root.widget.isOpen : true) && root.hasUpdates && !root.isUpdating
                        loops: 3

                        PropertyAnimation {
                            to: 1.04
                            duration: Constants.animUltraSlow * 2
                            easing.type: Easing.InOutQuad
                        }

                        PropertyAnimation {
                            to: 1
                            duration: Constants.animUltraSlow * 2
                            easing.type: Easing.InOutQuad
                        }

                    }

                }

            }

        }
    }

    component GithubWidget: Ui.Card {
        id: root

        clip: true
        contentPadding: Constants.sizeLg
        implicitWidth: 280
        implicitHeight: (GithubService.username !== "" ? profileLayout.implicitHeight : errorLayout.implicitHeight) + root.contentPadding * 2

        ColumnLayout {
            id: profileLayout

            anchors.fill: parent
            spacing: Constants.sizeSm
            visible: GithubService.username !== ""

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.sizeMd

                TapHandler {
                    onTapped: Qt.openUrlExternally("https://github.com/" + GithubService.username)
                }

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }

                Item {
                    id: avatarWrapper

                    width: 54
                    height: 54
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        id: gradientRing

                        anchors.fill: parent
                        radius: width / 2
                        scale: avatarHover.hovered ? 1.06 : 1

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: Theme.accent
                            }

                            GradientStop {
                                position: 1
                                color: Theme.accentComplementary
                            }

                        }

                        Behavior on scale {
                            NumberAnimation {
                                duration: Constants.animFast
                                easing.type: Easing.OutQuad
                            }

                        }

                        RotationAnimation on rotation {
                            from: 0
                            to: 360
                            duration: Constants.animUltraSlow * 2
                            loops: Animation.Infinite
                            running: GithubService.isFetching && Constants.durationFactor > 0
                            onRunningChanged: {
                                if (!running)
                                    gradientRing.rotation = 0;

                            }
                        }

                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 50
                        height: 50
                        radius: width / 2
                        color: Theme.bg
                    }

                    Item {
                        id: avatarContainer

                        anchors.centerIn: parent
                        width: 44
                        height: 44

                        Ui.SvgIcon {
                            anchors.centerIn: parent
                            icon: "github"
                            iconSize: Constants.sizeLg
                            color: Theme.muted
                            visible: userImage.status !== Image.Ready
                        }

                        Image {
                            id: userImage

                            anchors.fill: parent
                            source: GithubService.avatarUrl
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(88, 88)
                            mipmap: true
                            visible: false
                            antialiasing: true
                            cache: false
                        }

                        Rectangle {
                            id: mask

                            anchors.fill: parent
                            radius: width / 2
                            visible: false
                            antialiasing: true
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: userImage
                            maskEnabled: true
                            // Keep a real 0..1 alpha ramp so the antialiased circle
                            // edge is not promoted to fully opaque by MultiEffect.
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                            visible: userImage.status === Image.Ready

                            maskSource: ShaderEffectSource {
                                visible: false
                                hideSource: true
                                smooth: true
                                sourceItem: mask
                            }

                        }

                    }

                    HoverHandler {
                        id: avatarHover
                    }

                }

                ColumnLayout {
                    spacing: Constants.size3Xs
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter

                    Ui.ThemedText {
                        text: GithubService.fullName || GithubService.username
                        customSize: Constants.sizeMd
                        font.bold: true
                        color: Theme.fg
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Ui.ThemedText {
                        text: "@" + GithubService.username
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                }

            }

            Ui.ThemedText {
                visible: GithubService.bio !== ""
                text: GithubService.bio
                color: Theme.fg
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                maximumLineCount: 2
                elide: Text.ElideRight

                font {
                    italic: true
                }

            }

            Ui.Divider {
            }

            ColumnLayout {
                id: statsLayout

                Layout.fillWidth: true
                spacing: Constants.size2Xs

                Ui.InfoRow {
                    visible: GithubService.hasToken
                    icon: "commit"
                    label: "Total Commits"
                    value: String(GithubService.totalCommits)
                }

                Ui.InfoRow {
                    icon: "star"
                    label: "Total Stars"
                    value: String(GithubService.totalStars)
                }

                Ui.InfoRow {
                    icon: "code"
                    label: "Repositories"
                    value: String(GithubService.publicRepos + (GithubService.hasToken ? GithubService.privateRepos : 0))
                }

                Ui.InfoRow {
                    icon: "fork"
                    label: "Total Forks"
                    value: String(GithubService.totalForks)
                }

            }

            Ui.Card {
                Layout.fillWidth: true
                backgroundColor: Theme.bgSecondary
                contentPadding: Constants.sizeSm
                visible: GithubService.topRepoName !== "..." && GithubService.topRepoName !== "None"
                scale: repoHover.hovered ? 1.02 : 1
                radius: Constants.sizeSm
                useBorder: false

                TapHandler {
                    onTapped: Qt.openUrlExternally("https://github.com/" + GithubService.username + "/" + GithubService.topRepoName)
                }

                HoverHandler {
                    id: repoHover

                    cursorShape: Qt.PointingHandCursor
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Constants.size2Xs

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Constants.sizeXs

                        Ui.SvgIcon {
                            icon: "star-filled"
                            flat: true
                            iconColor: Theme.accent
                            iconSize: Constants.sizeSm + 2
                        }

                        Ui.ThemedText {
                            text: GithubService.topRepoName.replace(/^.*\//, "")
                            font.bold: true
                            color: Theme.fg
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                    }

                    Ui.ThemedText {
                        visible: GithubService.topRepoDesc !== ""
                        text: GithubService.topRepoDesc
                        customSize: Constants.sizeXs + 2
                        color: Theme.muted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: Constants.sizeMd

                        RowLayout {
                            spacing: Constants.size2Xs
                            visible: GithubService.topRepoLang !== ""

                            Rectangle {
                                width: Constants.size2Xs + 2
                                height: Constants.size2Xs + 2
                                radius: height / 2
                                color: Theme.accent
                            }

                            Ui.ThemedText {
                                text: GithubService.topRepoLang
                                customSize: Constants.sizeXs + 2
                                color: Theme.muted
                            }

                        }

                        RowLayout {
                            spacing: Constants.size2Xs
                            visible: GithubService.topRepoStars > 0

                            Ui.SvgIcon {
                                icon: "star"
                                flat: true
                                iconColor: Theme.accent
                                iconSize: Constants.sizeXs + 2
                            }

                            Ui.ThemedText {
                                text: String(GithubService.topRepoStars)
                                customSize: Constants.sizeXs + 2
                                color: Theme.muted
                            }

                        }

                        RowLayout {
                            spacing: Constants.size2Xs
                            visible: GithubService.topRepoForks > 0

                            Ui.SvgIcon {
                                icon: "fork"
                                flat: true
                                iconColor: Theme.accent
                                iconSize: Constants.sizeXs + 2
                            }

                            Ui.ThemedText {
                                text: String(GithubService.topRepoForks)
                                customSize: Constants.sizeXs + 2
                                color: Theme.muted
                            }

                        }

                    }

                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Constants.animFast
                        easing.type: Easing.OutQuad
                    }

                }

            }

        }

        ColumnLayout {
            id: errorLayout

            anchors.fill: parent
            anchors.margins: Constants.sizeLg
            visible: GithubService.username === ""
            spacing: Constants.sizeSm

            Item {
                Layout.fillHeight: true
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 64
                height: 64
                radius: width / 2
                color: Theme.bgSecondary

                Ui.SvgIcon {
                    anchors.centerIn: parent
                    icon: "github"
                    iconSize: Constants.size4Xl
                    flat: true
                    iconColor: Theme.accent
                }

            }

            Item {
                Layout.preferredHeight: Constants.sizeXs
            }

            Ui.ThemedText {
                text: "Username Required"
                color: Theme.fg
                customSize: Constants.sizeMd
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            Ui.ThemedText {
                text: "Configure your GitHub username in settings to view your statistics."
                color: Theme.muted
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignHCenter
            }

            Item {
                Layout.preferredHeight: Constants.sizeXs
            }

            Ui.ThemedButton {
                text: "Configure"
                Layout.alignment: Qt.AlignHCenter
                onClicked: {
                    AppState.pendingSettingsTab = 4;
                    AppState.openWidget("eclipse_settings");
                }
            }

            Item {
                Layout.fillHeight: true
            }

        }
    }
}
