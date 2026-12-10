import AppKit
import XCTest
@testable import GalEverythingMac

/// Run only in a disposable comparison checkout, using the same inputs on both revisions.
final class PlayerBenchmark: XCTestCase {
    @MainActor
    func testNativePlayerCosts() async throws {
        let pages = [PageInputModel(page_number: 1, text: "# 波形\n频率是指单位时间内周期变化的次数。", lines: [])]
        let request = GenerateRequestModel(title: "Bench", source_name: "bench.md", player_name: "Player",
            heroine: "mio", style: .daily, max_chapters: 8, pages: pages)
        let raw = try XCTUnwrap(GalCoreBridge.generateGameJSON(request: request))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        var chapters = try XCTUnwrap(object["chapters"] as? [[String: Any]])
        chapters[0]["script"] = (0..<6000).map { i in
            ["op":"say","char":"mio","text":"第 \(i) 条测量记录，记录各次实验温度。","expr":"normal"]
        }
        object["chapters"] = chapters
        let encoded = try JSONSerialization.data(withJSONObject: object)
        let script = String(decoding: encoded, as: UTF8.self)

        func measureMs(_ work: () throws -> Void) rethrows -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            try work()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }
        func record(_ key: String, _ samples: [Double], percentile: Double = 0.5) {
            let values = samples.sorted()
            let result = values[Int((Double(values.count - 1) * percentile).rounded())]
            print("GAL_BENCH \(key) \(String(format: "%.3f",result)) ms")
        }
        var session: GalRuntimeSession?
        var opening: [Double] = []
        for _ in 0..<9 {
            session = nil
            opening.append(measureMs { session = GalRuntimeSession(gameJSON: script) })
        }
        record("open_6000_cmds_median", opening)
        let running = try XCTUnwrap(session)
        record("step_p95", (0..<400).map { _ in measureMs { _ = running.step() } }, percentile: 0.95)

        let pack = try XCTUnwrap(ProcessInfo.processInfo.environment["GAL_BENCH_PACK"])
        AssetLoader.shared.customPackPath = pack
        let actors = ["mio","reika","chinatsu","shiori","hina","rena"]
        var requests: [Double] = [], ready: [Double] = []
        for id in actors {
            let start = DispatchTime.now().uptimeNanoseconds
            var image: NSImage?
            requests.append(measureMs { image = AssetLoader.shared.spriteImage(charId: id, expr: "happy") })
            while image == nil && DispatchTime.now().uptimeNanoseconds - start < 5_000_000_000 {
                try await Task.sleep(nanoseconds: 1_000_000)
                image = AssetLoader.shared.spriteImage(charId: id, expr: "happy")
            }
            let loaded = try XCTUnwrap(image)
            _ = loaded.cgImage(forProposedRect: nil, context: nil, hints: nil)
            ready.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        record("sprite_main_request_median",requests)
        record("sprite_bitmap_ready_median",ready)
    }
}
