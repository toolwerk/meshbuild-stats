// Prüft eine Ed25519-Signatur, wie Sparkle es vor dem Einsetzen tut (scripts/sparkle-feed.sh).
// So fällt ein falscher Schlüssel im Secret beim Release auf und nicht erst, wenn alle
// installierten Apps das Update ablehnen.
//
//   swift scripts/ed25519-verify.swift <öffentlicher Schlüssel, base64> <Signatur, base64> <datei>
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4,
      let keyData = Data(base64Encoded: args[1]),
      let signature = Data(base64Encoded: args[2]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
      let file = FileManager.default.contents(atPath: args[3])
else {
    FileHandle.standardError.write(Data("ed25519-verify: Aufruf oder Eingabe ungültig\n".utf8))
    exit(2)
}
exit(key.isValidSignature(signature, for: file) ? 0 : 1)
