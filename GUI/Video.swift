import Combine
import UniformTypeIdentifiers
import SwiftUI
import AVKit
import CoreImage

extension Notification.Name {
    static let videoToggle = Notification.Name("ZFilter.videoToggle")
}

enum VideoMedia {
    static func isVideo(_ path: String) -> Bool {
        ["mov","mp4","m4v","avi","mkv","mts","m2ts"].contains((path as NSString).pathExtension.lowercased())
    }
    static func poster(_ path: String) -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
        generator.maximumSize = CGSize(width: 320,height: 320)
        generator.appliesPreferredTrackTransform = true
        return try? generator.copyCGImage(at: .zero,actualTime: nil)
    }
}

struct VideoLUT {
    let name: String
    let dimension: Int
    let rgba: Data
    static let original = VideoLUT(name: "原片",dimension: 0,rgba: Data())
    static let presets = ["cube","dat"].flatMap { Bundle.main.urls(forResourcesWithExtension: $0,subdirectory: "LUTs") ?? [] }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    static func read(_ url: URL) throws -> VideoLUT {
        let invalid = FileActions.failure("无法载入 LUT。请选择 2–65 阶、输入范围 0–1 的标准三维 .cube 文件。")
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 32*1024*1024 else { throw invalid }
        var n = 0
        var values = [Float]()
        let text = try String(contentsOf: url,encoding: .utf8).trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}"))
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
            guard let first = fields.first else { continue }
            switch first {
            case "TITLE", "BMD_TITLE": continue
            case "LUT_3D_SIZE", "3DLUTSIZE":
                guard n == 0, fields.count == 2, let dim = Int(fields[1]), (2...65).contains(dim) else { throw invalid }
                n = dim
            case "DOMAIN_MIN","DOMAIN_MAX":
                guard fields.count == 4, fields.dropFirst().allSatisfy({ Float($0) == (first == "DOMAIN_MIN" ? 0 : 1) }) else { throw invalid }
            case "LUT_3D_INPUT_RANGE":
                guard fields.count == 3, Float(fields[1]) == 0, Float(fields[2]) == 1 else { throw invalid }
            default:
                guard fields.count == 3, values.count < n*n*n*4 else { throw invalid }
                for field in fields {
                    guard let value = Float(field),value.isFinite else { throw invalid }
                    values.append(value)
                }
                values.append(1)
            }
        }
        guard n > 0, values.count == n*n*n*4 else { throw invalid }
        if url.pathExtension == "dat" {
            // Resolve DAT stores blue fastest. Core Image expects red fastest.
            for b in 0..<n {
                for r in 0..<b {
                    for g in 0..<n {
                        let first = ((b*n+g)*n+r)*4, second = ((r*n+g)*n+b)*4
                        for channel in 0..<3 { values.swapAt(first+channel,second+channel) }
                    }
                }
            }
        }
        return VideoLUT(name: url.deletingPathExtension().lastPathComponent,dimension: n,rgba: values.withUnsafeBytes { Data($0) })
    }
    // Tables take encoded camera samples. Do not linearize Log a second time.
    static let context = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])
    func composition(for asset: AVAsset) async throws -> AVVideoComposition {
        try await AVVideoComposition.videoComposition(with: asset, applyingCIFiltersWithHandler: { request in
            let result = request.sourceImage.applyingFilter("CIColorCube", parameters: [
                "inputCubeDimension": self.dimension, "inputCubeData": self.rgba
            ])
            request.finish(with: result, context: Self.context)
        })
    }
}

struct VideoLUTMenu: View {
    @Binding var lut: VideoLUT
    @State private var message: String?
    @Binding var imported: VideoLUT?
    @State private var request = UUID()
    var body: some View {
        Menu {
            Button("原片 · 关闭 LUT") { request = UUID(); lut = .original }
            Section("DaVinci Resolve · 相机 LUT") {
                ForEach(VideoLUT.presets,id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { load(url) }
                }
            }
            if let imported { Button(imported.name) { request = UUID(); lut = imported } }
            Button("导入 .cube…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = false
                panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
                if panel.runModal() == .OK, let url = panel.url { load(url, external: true) }
            }
        } label: {
            Label(lut.dimension == 0 ? "LUT" : lut.name,systemImage: "camera.filters").lineLimit(1).frame(maxWidth: 146)
        }.menuStyle(.borderlessButton).fixedSize().help("手动匹配拍摄曲线和色域，仅用于预览")
        .alert("LUT 读取失败",isPresented: Binding(get: { message != nil },set: { _ in message = nil })) {
            Button("好") {}
        } message: { Text(message ?? "") }
    }
    private func load(_ url: URL, external: Bool = false) {
        let token = UUID(); request = token
        Task {
            do {
                let result = try await Task.detached { try VideoLUT.read(url) }.value
                guard request == token else { return }
                if external { imported = result }
                lut = result
            } catch { if request == token { message = error.localizedDescription } }
        }
    }
}

struct VideoCanvas: View {
    let path: String
    let lut: VideoLUT
    @Binding var footerPlayer: AVPlayer?
    @State private var player = AVPlayer()
    @State private var problem: String?
    var body: some View {
        ZStack {
            NativePlayer(player: player)
            if let problem { Text(problem).padding(10).background(.regularMaterial,in: RoundedRectangle(cornerRadius: 10)) }
        }.task(id: lut.rgba) {
            problem = nil
            let item = player.currentItem ?? AVPlayerItem(url: URL(fileURLWithPath: path))
            do {
                guard try await item.asset.load(.isPlayable), try await !item.asset.loadTracks(withMediaType: .video).isEmpty
                else { problem = "此视频编码无法播放，或文件已损坏"; return }
                let composition = lut.dimension > 0 ? try await lut.composition(for: item.asset) : nil
                try Task.checkCancellation()
                item.videoComposition = composition
                if player.currentItem == nil { player.replaceCurrentItem(with: item) }
                else if player.rate == 0 { await player.seek(to: player.currentTime(),toleranceBefore: .zero,toleranceAfter: .zero) }
            } catch {
                if !Task.isCancelled { problem = "无法载入视频或预览 LUT · " + error.localizedDescription }
            }
        }.onReceive(NotificationCenter.default.publisher(for: .videoToggle)) { note in
            guard note.object as? String == path else { return }
            player.togglePlayback()
        }.onAppear { footerPlayer = player }
        .onDisappear {
            if footerPlayer === player { footerPlayer = nil }
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
    }
}

private extension AVPlayer {
    func togglePlayback() {
        guard let item = currentItem else { return }
        if rate == 0 {
            if item.currentTime() >= item.duration { seek(to: .zero) }
            play()
        } else { pause() }
    }
}

struct PlaybackBar: View {
    let player: AVPlayer
    @State private var timeObserver: Any?
    @State private var position = 0.0
    @State private var duration = 0.0
    @State private var dragging = false
    @State private var playing = false
    @State private var muted = false
    @State private var volume: Float = 1
    @State private var showVolume = false

    private func stamp(_ seconds: Double) -> String {
        let t = Int(seconds)
        return duration >= 3600
            ? String(format: "%d:%02d:%02d", t/3600, t/60%60, t%60)
            : String(format: "%02d:%02d", t/60, t%60)
    }

    var body: some View {
        HStack(spacing: 7) {
            Button { player.togglePlayback() } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
            }.help(playing ? "暂停 · 空格" : "播放 · 空格").accessibilityLabel(playing ? "暂停" : "播放")
            Text(stamp(position)).fixedSize()
            Slider(value: Binding(get: { position }, set: { value in
                position = value
                player.seek(to: CMTime(seconds: value, preferredTimescale: 600))
            }), in: 0...max(0.01,duration), onEditingChanged: { editing in
                dragging = editing
                if !editing {
                    player.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
            }).controlSize(.small).frame(minWidth: 105).disabled(duration <= 0)
                .accessibilityLabel("播放进度").accessibilityValue(stamp(position))
            Text(stamp(duration)).fixedSize().foregroundStyle(.secondary)
            Button { showVolume.toggle() } label: {
                Image(systemName: muted || volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }.help("音量").accessibilityLabel("音量")
                .popover(isPresented: $showVolume, arrowEdge: .top) {
                    HStack {
                        Button { player.isMuted.toggle() } label: {
                            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        }.accessibilityLabel(muted ? "取消静音" : "静音")
                        Slider(value: Binding(get: { volume }, set: {
                            player.volume = $0
                            player.isMuted = false
                        }), in: 0...1).frame(width: 112).accessibilityLabel("音量")
                    }.padding(10)
                }
        }.buttonStyle(ViewerToolStyle()).font(.system(size: 11)).monospacedDigit()
            .padding(.horizontal, 4).padding(.vertical, 2)
            .glassEffect(.regular, in: Capsule())
            .onReceive(player.publisher(for: \.rate)) { playing = $0 != 0 }
            .onReceive(player.publisher(for: \.volume)) { volume = $0 }
            .onReceive(player.publisher(for: \.isMuted)) { muted = $0 }
            .onReceive(player.publisher(for: \.currentItem)
                .compactMap { $0?.publisher(for: \.duration) }
                .switchToLatest().receive(on: DispatchQueue.main)) { length in
                duration = length.seconds.isFinite ? max(0,length.seconds) : 0
                let now = player.currentTime().seconds
                if !dragging, now.isFinite { position = min(duration,max(0,now)) }
            }
            .onAppear {
                timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1,timescale: 10), queue: .main) { time in
                    guard !dragging, time.seconds.isFinite else { return }
                    position = min(duration,max(0,time.seconds))
                }
            }
            .onDisappear {
                if let timeObserver { player.removeTimeObserver(timeObserver) }
                timeObserver = nil
            }
    }
}

private struct NativePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView,context: Context) {}
}

struct VideoDetails: View {
    let path: String
    @State private var detail = ""
    var body: some View {
        Text(detail).font(.system(size: 12)).monospacedDigit().task {
            let asset = AVURLAsset(url: URL(fileURLWithPath: path))
            do {
                guard let track = try await asset.loadTracks(withMediaType: .video).first else { return }
                let (size,transform,fps) = try await track.load(.naturalSize,.preferredTransform,.nominalFrameRate)
                let s = size.applying(transform)
                let duration = try await asset.load(.duration)
                detail = String(format: "%.0f × %.0f   ·   %.2f fps\n%.2f 秒", abs(s.width),abs(s.height),fps,duration.seconds)
            } catch { detail = "无法读取视频信息" }
        }
    }
}
