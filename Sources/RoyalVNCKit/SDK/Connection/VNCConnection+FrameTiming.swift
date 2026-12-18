#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

import Dispatch

/// Where the time of one framebuffer update went, to find out why the picture is slow. The SDK
/// asks for the next update only after this one is fully decoded, so one picture takes
/// `waitDuration + networkDuration + decodeDuration` (plus sending the next request).
/// See `VNCConnection.framebufferUpdateTimingHandler`.
public struct VNCFramebufferUpdateTiming: Sendable {
	/// From sending the latest update request before this update until its first byte arrived, in
	/// seconds: the network round trip plus the server finding and encoding the change (less when
	/// requests are sent ahead, see `VNCConnection.updateRequestPipelineDepth`). Includes the time
	/// nothing changed on the server's screen, so it is only meaningful while the picture is
	/// changing all the time (scrolling, video). nil when no request was sent before it.
	public let waitDuration: Double?
	/// Time spent waiting in network reads while receiving this update, in seconds: mostly
	/// transfer time of the update's bytes.
	public let networkDuration: Double
	/// The rest of the time between the update's first byte and its end, in seconds: decompressing
	/// and decoding the pixels into the framebuffer on this device.
	public let decodeDuration: Double
	/// Bytes of this update read from the network (after its message type byte).
	public let byteCount: Int
	/// Rectangles with pixels (not pseudo encodings such as the cursor).
	public let rectangleCount: Int
	/// Pixels updated, by frame encoding (`VNCFrameEncodingType` raw value, e.g. 16 = ZRLE, 6 = Zlib,
	/// 1 = CopyRect, 0 = Raw).
	public let pixelCountByEncoding: [Int32: Int]

	public var pixelCount: Int { pixelCountByEncoding.values.reduce(0, +) }
}

extension VNCFramebufferUpdateTiming {
	init(update: VNCProtocol.FramebufferUpdate,
		 reader: TimedNetworkReader,
		 requestSentAt: UInt64?,
		 receivedAt: UInt64,
		 finishedAt: UInt64) {
		func seconds(_ nanoseconds: UInt64) -> Double { Double(nanoseconds) / 1_000_000_000 }

		var pixels = [Int32: Int]()

		for rectangle in update.rectangles {
			pixels[rectangle.encodingType, default: 0] += Int(rectangle.width) * Int(rectangle.height)
		}

		let total = finishedAt >= receivedAt ? finishedAt - receivedAt : 0
		let network = min(reader.readNanoseconds, total)

		if let requestSentAt, receivedAt >= requestSentAt {
			waitDuration = seconds(receivedAt - requestSentAt)
		} else {
			waitDuration = nil
		}

		networkDuration = seconds(network)
		decodeDuration = seconds(total - network)
		byteCount = reader.byteCount
		rectangleCount = update.rectangles.count
		pixelCountByEncoding = pixels
	}
}

/// Passes reads through to the connection, counting bytes and the time spent waiting for them.
final class TimedNetworkReader: NetworkConnectionReading {
	let base: NetworkConnectionReading

	private(set) var byteCount = 0
	private(set) var readNanoseconds: UInt64 = 0

	init(base: NetworkConnectionReading) {
		self.base = base
	}

	func read(minimumLength: Int,
			  maximumLength: Int) async throws -> Data {
		let start = DispatchTime.now().uptimeNanoseconds
		let data = try await base.read(minimumLength: minimumLength,
									   maximumLength: maximumLength)
		readNanoseconds += DispatchTime.now().uptimeNanoseconds - start
		byteCount += data.count

		return data
	}
}
