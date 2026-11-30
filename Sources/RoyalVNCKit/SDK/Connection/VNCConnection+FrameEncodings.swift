#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

// MARK: - Changing frame encodings while connected
public extension VNCConnection {
	/// Asks the server to use other frame encodings from now on, without reconnecting. RFB allows a
	/// SetEncodings message at any time; every frame encoding the SDK can decode is set up when the
	/// connection is made, so only the server's choice changes. Useful to switch between a lossless
	/// encoding (ZRLE) and a lossy one (Tight with JPEG) depending on what the user is doing.
	///
	/// - Parameters:
	///   - frameEncodings: Frame encodings in order of preference, as in `Settings.frameEncodings`.
	///     CopyRect, Raw and the pseudo encodings are added as at connection time.
	///   - refreshFramebuffer: Also ask for the whole framebuffer again (non-incremental update), so
	///     what is on screen gets redrawn with the new encodings (e.g. sharp again after JPEG).
	/// - Returns: `false` if the encoding list was invalid and nothing was sent.
	@discardableResult
	func updateFrameEncodings(_ frameEncodings: [VNCFrameEncodingType],
							  refreshFramebuffer: Bool = false) -> Bool {
		guard let encodingTypes = try? orderedEncodingTypes(frameEncodings: frameEncodings) else {
			return false
		}

		enqueueClientToServerMessage(VNCProtocol.SetEncodings(encodingTypes: encodingTypes))

		if refreshFramebuffer,
		   let size = framebuffer?.size {
			enqueueClientToServerMessage(VNCProtocol.FramebufferUpdateRequest(incremental: false,
																			   xPosition: 0,
																			   yPosition: 0,
																			   width: size.width,
																			   height: size.height))
		}

		return true
	}
}
