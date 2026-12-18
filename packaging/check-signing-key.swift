import CryptoKit
import Foundation

// Sparkle's current key format is a base64-encoded 32-byte Ed25519 seed.
let expected = try String(contentsOfFile: "packaging/sparkle.pub", encoding: .utf8)
    .trimmingCharacters(in: .whitespacesAndNewlines)
guard let encoded = readLine(), let seed = Data(base64Encoded: encoded),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed),
      key.publicKey.rawRepresentation.base64EncodedString() == expected else {
    FileHandle.standardError.write(Data("Invalid or mismatched Scribe Bar signing key.\n".utf8))
    exit(1)
}
