import SwiftUI

/// The Music page: the cover as the dial, the song's progress round it (drag along the scale to move through it). With a
/// library playlist: the song and its controls on the left, the playlist on the right. Without one: the song on the
/// left, the controls on the right.
struct MusicPage: View {
    @ObservedObject var bridge: MusicBridge
    var coverSpace: Namespace.ID?
    @Environment(\.animationsPaused) private var paused
    /// Where a drag along the scale is, in seconds.
    @State private var dragged: Double?

    var body: some View {
        DialPage {
            VStack(alignment: .leading, spacing: 14) {
                song
                if hasList { controls }
            }
            .probe("music.info")
        } middle: {
            CoverDial(bridge: bridge, diameter: PageSize.dial, coverSpace: coverSpace,
                      seekable: true, dragged: $dragged)
                .probe("music.cover")
        } right: {
            if hasList, let list = bridge.playlist {
                playlist(list).probe("music.list")
            } else {
                controls
            }
        }
        .onAppear {
            bridge.refreshAll()
            bridge.loadPlaylist()
        }
        .onChange(of: bridge.track?.id) { _, _ in if !paused { bridge.loadPlaylist() } }
    }

    private var hasList: Bool { bridge.playlist?.isEmpty == false }

    @ViewBuilder private var song: some View {
        VStack(alignment: .leading, spacing: 4) {
            if bridge.permissionDenied {
                Text("Allow this app to control Music to see what's playing.")
                    .font(.app(13))
                    .foregroundStyle(Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let track = bridge.track {
                Text(track.title)
                    .font(.app(16, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                Text([track.artist, bridge.isMusicApp ? track.album : bridge.sourceName].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.app(11))
                    .foregroundStyle(Palette.text2)
                    .lineLimit(2)
                time(track).padding(.top, 2)
            } else {
                Text(bridge.lastPlayed?.title ?? "Music")
                    .font(.app(16, .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                Text(MusicBridge.isRunning ? "Nothing playing" : "Music isn't open").cardLabel()
            }
        }
        .onHide()
    }

    /// "1:14 / 4:21", following the finger while the scale is dragged.
    private func time(_ track: NowPlaying) -> some View {
        TimelineView(.animation(minimumInterval: 1, paused: paused || !bridge.isPlaying || dragged != nil)) { context in
            HStack(spacing: 4) {
                Text(Scrubber.format(dragged ?? bridge.currentPosition(at: context.date))).foregroundStyle(Palette.ice)
                Text("/ \(Scrubber.format(track.duration))").foregroundStyle(Palette.text2)
            }
            .font(.app(11))
            .monospacedDigit()
        }
    }

    @ViewBuilder private var controls: some View {
        if bridge.permissionDenied {
            CardButton(title: "Give access", active: true) { bridge.openPermissionSettings() }.frame(width: 120)
        } else if bridge.track != nil {
            HStack(spacing: 8) {
                if bridge.isMusicApp {
                    RoundButton(systemName: "shuffle", diameter: 26, lit: bridge.shuffle, help: "Shuffle") { bridge.toggleShuffle() }
                }
                RoundButton(systemName: "backward.fill", diameter: 30, help: "Previous") { bridge.previous() }
                RoundButton(systemName: bridge.isPlaying ? "pause.fill" : "play.fill", diameter: 40, main: true,
                            help: bridge.isPlaying ? "Pause" : "Play") { bridge.playPause() }
                RoundButton(systemName: "forward.fill", diameter: 30, help: "Next") { bridge.next() }
                if bridge.isMusicApp {
                    RoundButton(systemName: bridge.repeatMode == .one ? "repeat.1" : "repeat", diameter: 26, lit: bridge.repeatMode != .off,
                                help: "Repeat") { bridge.cycleRepeat() }
                }
            }
        } else {
            CardButton(systemName: "play.fill", title: "Play music", active: true, height: 32) { bridge.startMusic() }.frame(width: 128)
        }
    }

    private func playlist(_ list: [PlaylistTrack]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(list) { item in
                        SongRow(item: item, current: bridge.currentIndex == item.index - 1) { bridge.play(item) }
                            .id(item.index)
                    }
                }
            }
            // Seven whole rows: with the playing song in the middle, no row is cut in half at rest.
            .frame(height: SongRow.height * 7)
            .padding(4)
            .background(Recess())
            .onAppear { center(proxy) }
            .onChange(of: bridge.currentIndex) { _, _ in withAnimation(Motion.smooth) { center(proxy) } }
        }
    }

    private func center(_ proxy: ScrollViewProxy) {
        guard let index = bridge.currentIndex else { return }
        proxy.scrollTo(index + 1, anchor: .center)
    }
}

/// Title and length; the playing song in ice on a lit row, the rest in grey.
private struct SongRow: View {
    let item: PlaylistTrack
    let current: Bool
    let play: () -> Void
    @State private var hovering = false
    static let height: CGFloat = 24

    var body: some View {
        HStack(spacing: 8) {
            Text(item.title)
                .font(.app(13, current ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(Scrubber.format(item.duration))
                .font(.app(11))
                .monospacedDigit()
                .fixedSize()
        }
        .foregroundStyle(current ? Palette.ice : hovering ? Palette.text : Palette.text2)
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .background(Radius.shape(Radius.preset).fill(current ? Palette.buttonHi : hovering ? Palette.hover : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
        .onHover { h in withAnimation(Motion.quick) { hovering = h } }
    }
}
