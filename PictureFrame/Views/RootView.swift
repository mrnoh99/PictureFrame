import SwiftUI

/// 앱의 최상위 화면. 설정이 완료되면 액자 화면으로 전환한다.
struct RootView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var lightroomAuth: LightroomAuthService
    @EnvironmentObject private var audioPlayer: AudioPlayerService
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var controlsVisible = false
    @State private var hideControlsTask: Task<Void, Never>?

    private let photoLib = PhotoLibraryService()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if settings.selectedAlbums.isEmpty {
                WelcomeView(showSettings: $showSettings)
            } else {
                frameView
                    .onTapGesture {
                        if !settings.alwaysShowControls { revealControls() }
                    }
            }

            if !settings.selectedAlbums.isEmpty && (settings.alwaysShowControls || controlsVisible) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .padding(12)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .padding()
                .transition(.opacity)
            }
        }
        .onChange(of: settings.alwaysShowControls) { _, always in
            if always {
                hideControlsTask?.cancel()
                controlsVisible = false
            }
        }
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView(photoLib: photoLib)
                .environmentObject(settings)
        }
        .ignoresSafeArea()
        .onAppear(perform: syncMusic)
        .onChange(of: settings.musicEnabled) { _, _ in syncMusic() }
        .onChange(of: settings.musicTracks) { _, _ in syncMusic() }
        .onChange(of: settings.musicFolderTracks) { _, _ in syncMusic() }
        .onChange(of: settings.musicVolume) { _, newValue in audioPlayer.setVolume(newValue) }
        .onChange(of: settings.selectedAlbums.isEmpty) { _, _ in syncMusic() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { syncMusic() } else { audioPlayer.pause() }
        }
    }

    private func revealControls() {
        withAnimation { controlsVisible = true }
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { controlsVisible = false }
        }
    }

    private func syncMusic() {
        let shouldPlay = settings.musicEnabled
            && settings.hasAnyMusic
            && !settings.selectedAlbums.isEmpty
        audioPlayer.setTracks(settings.musicURLs)
        audioPlayer.setVolume(settings.musicVolume)
        if shouldPlay {
            audioPlayer.start()
        } else {
            audioPlayer.stop()
        }
    }

    private var frameView: some View {
        FrameHostView(photoLib: photoLib, lightroomAuth: lightroomAuth, settings: settings)
    }
}

/// FrameViewModel 을 한 번만 생성해 유지한다.
/// (body 가 다시 계산될 때마다 새 뷰모델/구독이 만들어지는 것을 방지 — 스플릿 뷰로 창 크기가 바뀌어도 재생성되지 않는다.)
private struct FrameHostView: View {
    @StateObject private var viewModel: FrameViewModel

    init(photoLib: PhotoLibraryService, lightroomAuth: LightroomAuthService, settings: SettingsStore) {
        _viewModel = StateObject(wrappedValue: FrameViewModel(
            settings: settings,
            photoLib: photoLib,
            lightroom: LightroomService(auth: lightroomAuth),
            folder: FolderPhotoService(settings: settings)))
    }

    var body: some View {
        FrameContainerView(viewModel: viewModel)
    }
}
