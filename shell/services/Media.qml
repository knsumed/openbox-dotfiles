pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The current player: the one that plays, else the last one that did, else the first.
Singleton {
    id: root

    readonly property var all: Mpris.players.values
    readonly property MprisPlayer active: all.find(p => p.isPlaying) ?? null
    property MprisPlayer last: null
    onActiveChanged: if (active) last = active
    readonly property MprisPlayer player: active ?? (all.includes(last) ? last : null) ?? all[0] ?? null

    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: player ? player.trackTitle || "Unknown title" : "Nothing playing"
    readonly property string art: player?.trackArtUrl ?? ""
    readonly property bool timed: player !== null && player.lengthSupported && player.length > 0
    readonly property bool seekable: timed && player.canSeek && player.positionSupported
    property real position: 0
    readonly property real progress: timed ? Math.max(0, Math.min(1, position / player.length)) : 0

    function sync() { position = player && player.positionSupported ? player.position : 0; }
    function seekTo(part) {
        if (!seekable)
            return;
        player.position = part * player.length;
        sync();
    }
    function skip(seconds) {
        if (!seekable)
            return;
        player.position = Math.max(0, Math.min(player.length - 1, player.position + seconds));
        sync();
    }

    Connections {
        target: root.player
        function onPositionChanged() { root.sync(); }
        function onLengthChanged() { root.askLyrics(); }
    }

    // MPRIS does not announce the position.
    Timer {
        interval: 250
        repeat: true
        triggeredOnStart: true
        running: root.playing
        onTriggered: root.sync()
    }

    // Shared clock of the waves and of the spinning cover, in ms. Stops with the music.
    property real beat: 0
    property real flow: playing ? 1 : 0 // waves flatten when paused
    Behavior on flow { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
    Timer {
        interval: 33
        repeat: true
        running: root.playing && (Daemon.config.widgets.player || Daemon.config.widgets.lyrics)
        onTriggered: root.beat += 33
    }

    // ---- lyrics
    readonly property string trackTitle: player?.trackTitle ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property string lyricsKey: artist + "|" + trackTitle
    // null while waiting; a late answer for the previous track is ignored
    readonly property var lyrics: Daemon.lyrics?.key === lyricsKey ? Daemon.lyrics : null
    readonly property bool wantLyrics: Daemon.connected && Daemon.config.widgets.lyrics && trackTitle !== ""
    onLyricsKeyChanged: askLyrics()
    onWantLyricsChanged: askLyrics()

    // Delayed: players send title, artist and length in separate signals.
    function askLyrics() { ask.restart(); }
    Timer {
        id: ask
        interval: 300
        onTriggered: {
            if (root.wantLyrics)
                Daemon.send({
                    cmd: "lyrics", title: root.trackTitle, artist: root.artist, album: root.player.trackAlbum ?? "",
                    duration: root.timed ? root.player.length : 0, url: String(root.player.metadata["xesam:url"] ?? "")
                });
        }
    }
}
