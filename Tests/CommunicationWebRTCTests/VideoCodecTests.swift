#if canImport(LiveKitWebRTC)
import Communication
import CommunicationWebRTC
import XCTest

/// WebRTC's two mandatory video codecs (RFC 7742) are offered and answered,
/// so a video line has one in common with any browser.
final class VideoCodecTests: XCTestCase {
    func testVP8AndH264AreOfferedAndVP8AloneIsAnswered() async throws {
        let connector = WebRTCConnector()
        let config = CommunicationConfiguration(iceServers: [])
        let caller = try connector.makePeerConnection(configuration: config)
        let callee = try connector.makePeerConnection(configuration: config)
        _ = try await caller.addTransceiver(kind: .video, direction: .sendRecv)
        let offer = try await caller.offer()
        XCTAssertTrue(offer.sdp.contains("VP8/90000"), "VP8 is offered")
        XCTAssertTrue(offer.sdp.contains("H264/90000"), "H.264 is offered")

        // A peer that has VP8 alone: the offer without its other codecs.
        try await callee.setRemoteDescription(CommunicationSessionDescription(kind: .offer, sdp: Self.only("VP8", in: offer.sdp)))
        let answer = try await callee.answer()
        XCTAssertTrue(answer.sdp.contains("VP8/90000"), "the answer takes VP8")
        XCTAssertFalse(answer.sdp.contains("m=video 0 "), "the video line is not refused")
        await caller.close()
        await callee.close()
    }

    /// `sdp` with one codec's payload type left on the video line.
    private static func only(_ codec: String, in sdp: String) -> String {
        let lines = sdp.components(separatedBy: "\r\n")
        let type = lines.first { $0.hasPrefix("a=rtpmap:") && $0.contains(" \(codec)/") }?
            .dropFirst("a=rtpmap:".count).prefix { $0.isNumber } ?? ""
        return lines.compactMap { line -> String? in
            if line.hasPrefix("m=video ") { return line.split(separator: " ").prefix(3).joined(separator: " ") + " \(type)" }
            for name in ["a=rtpmap:", "a=fmtp:", "a=rtcp-fb:"] where line.hasPrefix(name) {
                return line.hasPrefix("\(name)\(type) ") ? line : nil
            }
            return line
        }.joined(separator: "\r\n")
    }
}
#endif
