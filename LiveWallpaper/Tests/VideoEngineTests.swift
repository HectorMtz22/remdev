import AVFoundation
import XCTest
@testable import PlaybackCoordinator

/// Exercises the real AVFoundation pipeline against a tiny generated clip —
/// no windows, no audio track.
final class VideoEngineTests: XCTestCase {
    private static let clip = makeClip()

    /// Longer than the engine's first retry delay (2s).
    private let pastFirstRetry: TimeInterval = 3

    private func spin(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func startedEngine() -> VideoEngine {
        let engine = VideoEngine(url: Self.clip)
        engine.isMuted = true
        spin(1)
        return engine
    }

    private func postStall(for item: AVPlayerItem) {
        NotificationCenter.default.post(name: .AVPlayerItemPlaybackStalled, object: item)
    }

    func testStallWhilePausedDoesNotResumePlayback() {
        let engine = startedEngine()
        let item = engine.player.currentItem!
        engine.pause()
        postStall(for: item)
        spin(pastFirstRetry)
        XCTAssertEqual(engine.player.rate, 0)
        engine.tearDown()
    }

    func testPauseDuringPendingRetryIsRespectedByTheRetry() {
        let engine = startedEngine()
        postStall(for: engine.player.currentItem!)
        spin(0.2)
        engine.pause()
        spin(pastFirstRetry)
        XCTAssertEqual(engine.player.rate, 0)
        engine.tearDown()
    }

    func testStallOfAnotherPlayersItemIsIgnored() {
        let engine = startedEngine()
        let item = engine.player.currentItem!
        postStall(for: AVPlayerItem(url: Self.clip))
        spin(pastFirstRetry)
        // A retry empties the queue and builds a new looper with new items.
        XCTAssertTrue(engine.loopingItems.contains(item))
        engine.tearDown()
    }

    func testOwnStallRestartsPlayback() {
        let engine = startedEngine()
        let item = engine.player.currentItem!
        postStall(for: item)
        spin(pastFirstRetry)
        XCTAssertFalse(engine.loopingItems.contains(item))
        XCTAssertEqual(engine.player.rate, 1)
        engine.tearDown()
    }

    func testTearDownCancelsPendingRetry() {
        let engine = startedEngine()
        postStall(for: engine.player.currentItem!)
        spin(0.2)
        engine.tearDown()
        spin(pastFirstRetry)
        XCTAssertEqual(engine.player.rate, 0)
        XCTAssertNil(engine.player.currentItem)
    }

    func testReleasingEngineWithoutTearDownStopsItsPlayer() {
        var engine: VideoEngine? = startedEngine()
        let player = engine!.player
        engine = nil
        spin(0.5)
        XCTAssertEqual(player.rate, 0)
        XCTAssertNil(player.currentItem)
    }

    func testPlayAfterPauseResumes() {
        let engine = startedEngine()
        engine.pause()
        engine.play()
        spin(0.5)
        XCTAssertEqual(engine.player.rate, 1)
        engine.tearDown()
    }

    private static func makeClip() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VideoEngineTests-\(UUID().uuidString).mov")
        let writer = try! AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: 320, AVVideoHeightKey: 240
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 320,
                kCVPixelBufferHeightKey as String: 240
            ]
        )
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<60 {
            while !input.isReadyForMoreMediaData { usleep(1000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
            adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return url
    }
}
