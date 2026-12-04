import SwiftUI

struct AlbumsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var albums: [AlbumSummary] = []
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var hasLoadedInitialAlbums = false

    private var sortMode: AlbumSortMode {
        environment.settingsStore.settings.albumSortMode
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    AlbumSortSelectionView(sortMode: sortModeBinding)
                } label: {
                    HStack {
                        Text("Albums")
                        Spacer()
                        Text(sortMode.displayName)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if isLoading && albums.isEmpty {
                ProgressView()
            } else if let errorMessage, albums.isEmpty {
                Text(errorMessage)
                    .foregroundStyle(.red)
            } else if albums.isEmpty {
                Text(environment.settingsStore.settings.offlineOnly ? String(localized: "No downloaded albums.") : String(localized: "No albums found."))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(albums) { album in
                    NavigationLink {
                        AlbumDetailView(albumID: album.id, initialAlbum: album)
                    } label: {
                        AlbumRowView(
                            album: album,
                            isDownloaded: environment.downloadManager.hasLocalContent(albumID: album.id),
                            artworkURL: preferredCoverArtURL(environment: environment, albumID: album.id, coverArtID: album.coverArtID),
                            isCurrentPlaying: environment.playbackCoordinator.currentAlbum?.id == album.id
                        )
                    }
                    .accessibilityIdentifier("album.\(album.id)")
                }
            }
        }
        .navigationTitle("Albums")
        .task {
            guard !hasLoadedInitialAlbums else {
                return
            }
            hasLoadedInitialAlbums = true
            await loadAlbums()
        }
        .refreshable {
            await loadAlbums()
        }
        .onChange(of: environment.settingsStore.settings.albumSortMode) { _, _ in
            Task { await loadAlbums() }
        }
        .onChange(of: environment.settingsStore.settings.offlineOnly) { _, _ in
            Task { await loadAlbums() }
        }
    }

    private func loadAlbums() async {
        let requestedSort = sortMode
        let offlineOnly = environment.settingsStore.settings.offlineOnly
        let repository = environment.repository
        albums = offlineOnly ? [] : repository.cachedSnapshot.albumsBySort[requestedSort.rawValue] ?? []
        isLoading = albums.isEmpty
        errorMessage = nil

        let result: Result<[AlbumSummary], Error>
        do {
            if offlineOnly {
                result = .success(try await repository.albums(sortMode: requestedSort))
            } else {
                try await repository.refreshAlbumsInBackground(sortMode: requestedSort)?.value
                result = .success(repository.cachedSnapshot.albumsBySort[requestedSort.rawValue] ?? [])
            }
        } catch {
            result = .failure(error)
        }

        guard requestedSort == sortMode, offlineOnly == environment.settingsStore.settings.offlineOnly else { return }
        switch result {
        case .success(let refreshedAlbums):
            albums = refreshedAlbums
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private var sortModeBinding: Binding<AlbumSortMode> {
        Binding(
            get: { environment.settingsStore.settings.albumSortMode },
            set: { newValue in
                environment.settingsStore.settings.albumSortMode = newValue
                Task { await environment.settingsStore.persist() }
            }
        )
    }
}

struct AlbumSortSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var sortMode: AlbumSortMode

    var body: some View {
        List {
            sortRow(for: .alphabeticalByName)
            sortRow(for: .random)
            sortRow(for: .recentlyAdded)
            sortRow(for: .recentlyPlayed)
            sortRow(for: .mostPlayed)
        }
        .navigationTitle("Sort")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sortRow(for mode: AlbumSortMode) -> some View {
        Button {
            sortMode = mode
            dismiss()
        } label: {
            HStack {
                Text(mode.displayName)
                Spacer()
                if mode == sortMode {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.blue)
                }
            }
        }
    }
}
