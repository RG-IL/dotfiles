pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property string initialText
    signal leave
    signal closeChat

    property var models: []
    property string modelId: ""
    property string session: ""
    property var rows: []
    property var sessions: []
    property string page: "chat"
    property string request: ""
    property string error: ""
    readonly property bool busy: worker.running

    function nameOf(id: string): string {
        return id.replace(/^opencode\//, "").replace(/-free$/, "").replace(/-/g, " ").replace(/\b[a-z]/g, letter => letter.toUpperCase());
    }

    function run(action: string, extra: var): void {
        if (busy)
            return;
        error = "";
        request = JSON.stringify(Object.assign({action: action}, extra));
        worker.running = true;
    }

    function append(label: string, body: string): void {
        rows = [...rows, {label, body}];
        Qt.callLater(() => view.positionViewAtEnd());
    }

    function receive(data: var): void {
        if (data.error)
            error = data.error;
        if (data.models) {
            models = data.models;
            modelId = models[0] || "";
            if (!modelId)
                error = "No free OpenCode models found.";
        }
        if (data.sessions)
            sessions = data.sessions;
        if (data.session)
            session = data.session;
        if (data.rows) {
            rows = data.rows;
            page = "chat";
            Qt.callLater(() => view.positionViewAtEnd());
        }
        if (data.body)
            append(data.label, data.body);
    }

    function togglePage(target: string): void {
        if (busy)
            return;
        error = "";
        page = page === target ? "chat" : target;
        if (page === "history")
            run("list", {});
        else if (page === "models" && !models.length)
            run("models", {});
        else if (page === "chat")
            Qt.callLater(() => view.positionViewAtEnd());
        input.forceActiveFocus();
    }

    function select(index: int): void {
        if (busy || index < 0 || index >= view.count)
            return;
        if (page === "models") {
            modelId = models[index];
            page = "chat";
        } else if (page === "history") {
            run("load", {session: sessions[index].id});
        }
        input.forceActiveFocus();
    }

    function submit(): void {
        if (busy)
            return;
        if (page !== "chat") {
            select(view.currentIndex);
            return;
        }
        const query = input.text.trim();
        if (!query || !modelId)
            return;
        input.clear();
        append("You", query);
        run("ask", {session, query, model: modelId});
    }

    Component.onCompleted: {
        input.text = initialText;
        input.forceActiveFocus();
        run("models", {});
    }

    Process {
        id: worker
        command: [(Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia/menu/bin/launcher-chat"]
        stdinEnabled: true
        onStarted: {
            write(root.request + "\n");
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: data => root.receive(JSON.parse(data))
        }
        onExited: code => {
            stdinEnabled = true;
            if (code !== 0)
                root.error = "Chat stopped.";
        }
    }

    Row {
        id: toolbar
        spacing: Tokens.spacing.small

        IconTextButton {
            icon: root.page === "models" ? "expand_less" : "expand_more"
            text: root.modelId ? root.nameOf(root.modelId) : "Models"
            type: IconTextButton.Tonal
            checked: root.page === "models"
            onClicked: root.togglePage("models")
        }
        IconTextButton {
            icon: "history"
            text: "History"
            type: IconTextButton.Tonal
            checked: root.page === "history"
            onClicked: root.togglePage("history")
        }
        IconTextButton {
            icon: root.busy ? "stop_circle" : "edit_square"
            text: root.busy ? "Stop" : "New chat"
            type: IconTextButton.Tonal
            onClicked: {
                if (root.busy) {
                    worker.running = false;
                    return;
                }
                root.session = "";
                root.rows = [];
                root.page = "chat";
                root.error = "";
                input.clear();
                input.forceActiveFocus();
            }
        }
    }

    ListView {
        id: view
        anchors.top: toolbar.bottom
        anchors.bottom: status.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Tokens.spacing.medium
        anchors.bottomMargin: Tokens.spacing.small
        clip: true
        spacing: Tokens.spacing.small
        model: root.page === "models" ? root.models : root.page === "history" ? root.sessions : root.rows

        delegate: StyledRect {
            id: row
            required property var modelData
            required property int index
            readonly property bool chat: root.page === "chat"
            width: view.width
            height: copy.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.medium
            color: hover.hovered || (!chat && ListView.isCurrentItem) ? Colours.palette.m3surfaceContainerHigh : Colours.palette.m3surfaceContainer

            HoverHandler { id: hover }
            TapHandler {
                onTapped: {
                    if (row.chat)
                        Quickshell.clipboardText = row.modelData.body;
                    else
                        root.select(row.index);
                }
            }
            Column {
                id: copy
                x: Tokens.padding.medium
                y: Tokens.padding.medium
                width: parent.width - x * 2
                spacing: Tokens.spacing.small
                StyledText {
                    visible: row.chat
                    text: row.modelData.label || ""
                    color: Colours.palette.m3primary
                    font: Tokens.font.label.small
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: row.chat ? row.modelData.body || "" : root.page === "models" ? root.nameOf(String(row.modelData)) : row.modelData.date + "    " + row.modelData.title
                    font: Tokens.font.body.medium
                }
            }
        }
    }

    Column {
        anchors.centerIn: view
        visible: view.count === 0 && !root.busy
        spacing: Tokens.spacing.small
        MaterialIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.page === "chat" ? "auto_awesome" : root.page === "history" ? "history" : "neurology"
            color: Colours.palette.m3primary
            fontStyle: Tokens.font.icon.extraLarge
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.page === "chat" ? "Ask OpenCode" : root.page === "history" ? "No previous chats" : "No free models"
            font: Tokens.font.body.large
        }
        StyledText {
            visible: root.page === "chat"
            text: "What’s taking up space in my Downloads folder?"
            color: Colours.palette.m3onSurfaceVariant
        }
    }

    StyledText {
        id: status
        anchors.bottom: input.top
        anchors.bottomMargin: Tokens.spacing.small
        width: parent.width
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        text: root.error || (root.busy ? "Working…" : root.page !== "chat" ? (root.page === "history" ? "Choose a conversation to continue" : "Choose a free OpenCode model") : "Can run commands without asking  ·  Click a message to copy")
        color: root.error ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
    }

    IconButton {
        id: send
        anchors.right: parent.right
        anchors.verticalCenter: input.verticalCenter
        icon: "arrow_upward"
        implicitHeight: input.height
        isRound: true
        disabled: !input.text.trim() || root.busy || !root.modelId || root.page !== "chat"
        onClicked: root.submit()
    }

    SearchBar {
        id: input
        implicitWidth: parent.width
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: send.left
        anchors.rightMargin: Tokens.spacing.small
        searchIcon.text: "chat_bubble"
        crumbText: "AI"
        placeholderText: "Ask a question…"
        onCrumbClicked: root.leave()
        onAccepted: root.submit()
        Keys.onEscapePressed: {
            if (root.page !== "chat")
                root.togglePage(root.page);
            else
                root.closeChat();
        }
        Keys.onUpPressed: view.decrementCurrentIndex()
        Keys.onDownPressed: view.incrementCurrentIndex()
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Backspace && !text && !root.busy) {
                root.leave();
            } else {
                event.accepted = false;
                return;
            }
            event.accepted = true;
        }
    }
}
