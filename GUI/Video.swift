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
    static let presets = (Bundle.main.urls(forResourcesWithExtension: "rgb16",subdirectory: "LUTs") ?? [])
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    static func read(_ url: URL) throws -> VideoLUT {
        let invalid = FileActions.failure("无法载入 LUT。请选择 2–65 阶、输入范围 0–1 的标准三维 .cube 文件。")
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 32*1024*1024 else { throw invalid }
        var n = 0
        var values = [Float]()
        if url.pathExtension == "rgb16" {
            n = 33
            let data = try Data(contentsOf: url)
            guard data.count == n*n*n*6 else { throw invalid }
            data.withUnsafeBytes { bytes in
                for v in bytes.bindMemory(to: UInt16.self) {
                    values.append(Float(UInt16(littleEndian: v))/65535)
                    if values.count % 4 == 3 { values.append(1) }
                }
            }
        } else {
            let text = try String(contentsOf: url,encoding: .utf8).trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}"))
            for line in text.split(whereSeparator: \.isNewline) {
                let fields = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
                guard let first = fields.first else { continue }
                switch first {
                case "TITLE": continue
                case "LUT_3D_SIZE":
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
                        values.append(min(1,max(0,value)))
                    }
                    values.append(1)
                }
            }
            guard n > 0, values.count == n*n*n*4 else { throw invalid }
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
            Section("Log → Rec.709") {
                ForEach(VideoLUT.presets,id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { load(url) }
                }
            }
            if let imported { Button(imported.name) { request = UUID(); lut = imported } }
            Button("导入 .cube…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = false
                panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
                if panel.runModal() == .OK, let url = panel.url { load(url) }
            }
        } label: {
            Label(lut.dimension == 0 ? "LUT" : lut.name,systemImage: "camera.filters").lineLimit(1).frame(maxWidth: 146)
        }.menuStyle(.borderlessButton).fixedSize().help("手动匹配拍摄曲线和色域，仅用于预览")
        .alert("LUT 读取失败",isPresented: Binding(get: { message != nil },set: { _ in message = nil })) {
            Button("好") {}
        } message: { Text(message ?? "") }
    }
    private func load(_ url: URL) {
        let token = UUID(); request = token
        Task {
            do {
                let result = try await Task.detached { try VideoLUT.read(url) }.value
                guard request == token else { return }
                if url.pathExtension.lowercased() == "cube" { imported = result }
                lut = result
            } catch { if request == token { message = error.localizedDescription } }
        }
    }
}

struct VideoCanvas: View {
    let path: String
    let lut: VideoLUT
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
            if player.rate == 0 {
                if let item = player.currentItem, item.currentTime() >= item.duration { player.seek(to: .zero) }
                player.play()
            } else { player.pause() }
        }.onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
    }
}

private struct NativePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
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
