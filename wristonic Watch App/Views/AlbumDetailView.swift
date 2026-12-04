import SwiftUI

struct AlbumDetailView: View {
    @EnvironmentObject private var environment: AppEnvironment
    let albumID: String
    let initialAlbum: AlbumSummary?

    @State private var albumDetail: AlbumDetail?
    @State private var errorMessage: String?
    @State private var loadedAlbumID: String?
    @State private var showNowPlaying = false
    @State private var nowPlayingLaunchContext: NowPlayingLaunchContext?
    @State private var showDeleteDownloadConfirmation = false

    var body: some View {
        List {
            if let albumDetail {
                primaryPlayAction(albumDetail: albumDetail)
                header(albumDetail: albumDetail)
                actions(albumDetail: albumDetail)
                tracks(albumDetail: albumDetail)
            } else if let initialAlbum {
                header(album: initialAlbum, detailText: summaryDetailText(for: initialAlbum))
                tracksLoadingSection()
            } else if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(initialAlbum?.displayName ?? String(localized: "Album"))
        .task(id: albumID) {
            await loadAlbum()
        }
        .navigationDestination(isPresented: $showNowPlaying) {
            NowPlayingView(launchContext: nowPlayingLaunchContext)
        }
        .confirmationDialog("Delete downloaded album from this watch?", isPresented: $showDeleteDownloadConfirmation) {
            Button("Delete Album Download", role: .destructive) {
                guard let albumDetail else { return }
                environment.downloadManager.deleteDownloadedAlbum(albumID: albumDetail.album.id)
            }
        }
    }

    @ViewBuilder
    private func primaryPlayAction(albumDetail: AlbumDetail) -> some View {
        Section {
            PlayActionControl(title: "Play Album", isDisabled: false) {
                nowPlayingLaunchContext = .album(albumDetail.album)
                showNowPlaying = true
                Task {
                    await environment.playbackCoordinator.play(
                        albumDetail: albumDetail,
                        startAt: 0,
                        shuffled: environment.settingsStore.settings.isShuffleEnabled
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func header(albumDetail: AlbumDetail) -> some View {
        header(album: albumDetail.album, detailText: trackCountText(albumDetail.tracks.count))
    }

    @ViewBuilder
    private func header(album: AlbumSummary, detailText: String?) -> some View {
        Section {
            VStack(alignment: .center, spacing: 10) {
                ArtworkView(
                    url: preferredCoverArtURL(environment: environment, albumID: album.id, coverArtID: album.coverArtID),
                    dimension: 96
                )

                VStack(alignment: .center, spacing: 3) {
                    HStack(spacing: 6) {
                        DownloadIndicatorView(isVisible: environment.downloadManager.hasLocalContent(albumID: album.id))
                        Text(album.displayName)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)

                    if let year = album.year, year > 0 {
                        Text(String(year))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    Text(album.displayArtistName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let detailText {
                        Text(detailText)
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
    }

    @ViewBuilder
    private func actions(albumDetail: AlbumDetail) -> some View {
        Section("Actions") {
            if isCurrentAlbumPlaying(albumDetail) {
                Button("Open Player") {
                    nowPlayingLaunchContext = nil
                    showNowPlaying = true
                }
            }

            let state = environment.downloadManager.state(for: albumDetail.album.id)
            if state.status == .downloading || state.status == .queued {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: state.progress) {
                        Text(state.status == .queued ? String(localized: "Queued") : String(localized: "Downloading"))
                    }

                    Text(downloadProgressText(for: albumDetail.album.id))
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if let speedText = downloadSpeedText(for: albumDetail.album.id) {
                        Text(speedText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Button(environment.downloadManager.hasLocalContent(albumID: albumDetail.album.id) ? String(localized: "Redownload Album") : String(localized: "Download Album")) {
                    environment.downloadManager.enqueue(albumDetail: albumDetail)
                }
            }

            if environment.downloadManager.hasLocalContent(albumID: albumDetail.album.id) {
                Button("Delete Downloaded Album", role: .destructive) {
                    showDeleteDownloadConfirmation = true
                }
            }

            Button(environment.downloadManager.isPinned(albumID: albumDetail.album.id) ? String(localized: "Unpin Album") : String(localized: "Pin Album")) {
                environment.downloadManager.togglePin(albumID: albumDetail.album.id)
            }
        }
    }

    @ViewBuilder
    private func tracks(albumDetail: AlbumDetail) -> some View {
        Section("Tracks") {
            ForEach(Array(albumDetail.tracks.enumerated()), id: \.element.id) { index, track in
                Button {
                    nowPlayingLaunchContext = .album(albumDetail.album)
                    showNowPlaying = true
                    Task {
                        await environment.playbackCoordinator.play(albumDetail: albumDetail, startAt: index)
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.displayTitle)
                                .lineLimit(1)
                            if let duration = track.duration {
                                Text(durationString(duration))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if environment.downloadManager.localFileURL(for: track) != nil {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(.blue)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 8)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(environment.playbackCoordinator.isCurrentTrack(track) ? Color.blue : Color.clear)
                            .frame(width: 3)
                            .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tracksLoadingSection() -> some View {
        Section("Tracks") {
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
            } else {
                ProgressView("Loading tracks")
            }
        }
    }

    private func loadAlbum() async {
        guard loadedAlbumID != albumID, !Task.isCancelled else { return }

        let repository = environment.repository
        albumDetail = repository.storedAlbumDetail(for: albumID)
        errorMessage = nil

        do {
            let detail = try await repository.albumDetail(albumID: albumID)
            guard !Task.isCancelled else { return }
            albumDetail = detail
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        loadedAlbumID = albumID
    }

    private func durationString(_ duration: TimeInterval) -> String {
        LocalizedFormatting.duration(duration)
    }

    private func summaryDetailText(for album: AlbumSummary) -> String? {
        album.songCount > 0 ? trackCountText(album.songCount) : String(localized: "Loading tracks")
    }

    private func trackCountText(_ count: Int) -> String {
        LocalizedFormatting.tracks(count)
    }

    private func isCurrentAlbumPlaying(_ albumDetail: AlbumDetail) -> Bool {
        environment.playbackCoordinator.currentAlbum?.id == albumDetail.album.id
    }

    private func downloadProgressText(for albumID: String) -> String {
        guard let record = environment.downloadManager.records.first(where: { $0.album.id == albumID }) else {
            return ""
        }

        let downloadedCount = record.downloadedTracks.count
        let totalCount = record.tracks.count
        guard totalCount > 0 else {
            return record.state.status == .queued ? String(localized: "Waiting to start") : String(localized: "Preparing download")
        }

        return LocalizedFormatting.downloadProgress(downloadedCount, total: totalCount)
    }

    private func downloadSpeedText(for albumID: String) -> String? {
        guard
            let record = environment.downloadManager.records.first(where: { $0.album.id == albumID }),
            let speed = record.state.transferRateBytesPerSecond,
            speed > 0
        else {
            return nil
        }

        return LocalizedFormatting.transferRate(speed)
    }
}
