import SwiftUI

enum NowPlayingLaunchContext {
    case album(AlbumSummary)
    case playlist(PlaylistSummary)
    case radio(InternetRadioStation)
}

struct NowPlayingView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var showAlbumDetail = false
    @State private var showArtistDetail = false
    @State private var showPlaylistDetail = false
    let launchContext: NowPlayingLaunchContext?

    init(launchContext: NowPlayingLaunchContext? = nil) {
        self.launchContext = launchContext
    }

    var body: some View {
        List {
            if let station = environment.playbackCoordinator.currentRadioStation {
                Section {
                    VStack(alignment: .center, spacing: 10) {
                        NowPlayingPlayPauseButton()

                        ArtworkView(
                            url: radioCoverArtURL(for: station.coverArtID),
                            dimension: 96
                        )

                        VStack(alignment: .center, spacing: 3) {
                            Text(station.displayName)
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Internet Radio")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            if environment.playbackCoordinator.isBuffering {
                                Label("Buffering...", systemImage: "dot.radiowaves.left.and.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if let homePageURL = station.homePageURL {
                                Text(homePageURL.host() ?? homePageURL.absoluteString)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else if let track = environment.playbackCoordinator.currentTrack {
                Section {
                    VStack(alignment: .center, spacing: 10) {
                        NowPlayingPlayPauseButton()

                        ArtworkView(
                            url: nowPlayingCoverArtURL(),
                            dimension: 96
                        )

                        VStack(alignment: .center, spacing: 3) {
                            Text(environment.playbackCoordinator.currentPlaylist?.displayName ?? track.displayAlbumName)
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(track.displayArtistName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(environment.playbackCoordinator.currentPlaylist == nil ? track.displayTitle : "\(track.displayAlbumName) - \(track.displayTitle)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)

                    NowPlayingControlsView()

                    if environment.playbackCoordinator.duration > 0 {
                        HStack {
                            Text(timeString(environment.playbackCoordinator.elapsed))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()

                            ProgressView(
                                value: environment.playbackCoordinator.elapsed,
                                total: environment.playbackCoordinator.duration
                            )
                            .frame(maxWidth: .infinity)

                            Text(timeString(environment.playbackCoordinator.duration))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                Section("Controls") {
                    if environment.playbackCoordinator.currentRadioStation == nil {
                        Button(repeatButtonTitle) {
                            environment.playbackCoordinator.toggleRepeatAlbum()
                        }
                    }
                    if environment.playbackCoordinator.currentPlaylist != nil {
                        Button("Go To Playlist") {
                            showPlaylistDetail = true
                        }
                    }
                    if currentAlbum != nil {
                        Button("Go To Album") {
                            showAlbumDetail = true
                        }
                    }
                    if currentArtist != nil {
                        Button("Go To Artist") {
                            showArtistDetail = true
                        }
                    }
                }
            } else if let launchContext {
                launchPlaceholder(for: launchContext)
            } else {
                Text("Nothing is playing.")
                    .foregroundStyle(.secondary)
            }

            if let error = environment.playbackCoordinator.lastError {
                Text(error)
                    .foregroundStyle(.red)
            }
        }
        .navigationTitle("Now Playing")
        .navigationDestination(isPresented: $showAlbumDetail) {
            if let album = currentAlbum {
                AlbumDetailView(albumID: album.id, initialAlbum: album)
            }
        }
        .navigationDestination(isPresented: $showPlaylistDetail) {
            if let playlist = environment.playbackCoordinator.currentPlaylist {
                PlaylistDetailView(playlistID: playlist.id, initialPlaylist: playlist)
            }
        }
        .navigationDestination(isPresented: $showArtistDetail) {
            if let artist = currentArtist {
                ArtistDetailView(artist: artist)
            }
        }
    }

    private var currentArtist: ArtistSummary? {
        guard let track = environment.playbackCoordinator.currentTrack else {
            return nil
        }
        return ArtistSummary(id: track.artistID, name: track.artistName, albumCount: 0)
    }

    @ViewBuilder
    private func launchPlaceholder(for context: NowPlayingLaunchContext) -> some View {
        switch context {
        case .album(let album):
            startingPlaceholder(
                title: album.displayName,
                subtitle: album.displayArtistName,
                artworkURL: preferredCoverArtURL(environment: environment, albumID: album.id, coverArtID: album.coverArtID)
            )
        case .playlist(let playlist):
            startingPlaceholder(
                title: playlist.displayName,
                subtitle: playlist.owner ?? String(localized: "Playlist"),
                artworkURL: playlistArtworkURL(for: playlist)
            )
        case .radio(let station):
            startingPlaceholder(
                title: station.displayName,
                subtitle: String(localized: "Internet Radio"),
                artworkURL: radioCoverArtURL(for: station.coverArtID)
            )
        }
    }

    private func startingPlaceholder(title: String, subtitle: String, artworkURL: URL?) -> some View {
        Section {
            VStack(alignment: .center, spacing: 10) {
                Button {} label: {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(true)
                .accessibilityLabel("Starting playback")

                ArtworkView(url: artworkURL, dimension: 96)

                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Label("Starting...", systemImage: "play.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var currentAlbum: AlbumSummary? {
        if let album = environment.playbackCoordinator.currentAlbum {
            return album
        }
        guard let track = environment.playbackCoordinator.currentTrack else {
            return nil
        }
        return AlbumSummary(
            id: track.albumID,
            name: track.albumName,
            artistID: track.artistID,
            artistName: track.artistName,
            coverArtID: nil,
            songCount: 0,
            duration: nil,
            year: nil,
            createdAt: nil
        )
    }

    private var repeatButtonTitle: String {
        if environment.playbackCoordinator.currentPlaylist == nil {
            return environment.playbackCoordinator.isRepeatingAlbum
                ? String(localized: "Repeat Album On") : String(localized: "Repeat Album Off")
        }
        return environment.playbackCoordinator.isRepeatingAlbum
            ? String(localized: "Repeat Playlist On") : String(localized: "Repeat Playlist Off")
    }

    private func nowPlayingCoverArtURL() -> URL? {
        if let album = environment.playbackCoordinator.currentAlbum {
            return preferredCoverArtURL(environment: environment, albumID: album.id, coverArtID: album.coverArtID)
        }
        if let playlist = environment.playbackCoordinator.currentPlaylist {
            if let localURL = environment.downloadManager.localPlaylistCoverArtURL(for: playlist.id) {
                return localURL
            }
            return radioCoverArtURL(for: playlist.coverArtID)
        }
        return nil
    }

    private func playlistArtworkURL(for playlist: PlaylistSummary) -> URL? {
        if let localURL = environment.downloadManager.localPlaylistCoverArtURL(for: playlist.id) {
            return localURL
        }
        return radioCoverArtURL(for: playlist.coverArtID)
    }

    private func radioCoverArtURL(for coverArtID: String?) -> URL? {
        do {
            return try environment.makeClient().coverArtURL(for: coverArtID)
        } catch {
            return nil
        }
    }

    private func timeString(_ time: TimeInterval) -> String {
        LocalizedFormatting.duration(time)
    }
}
