import Foundation
import zlib

/// Archive ZIP minimale, méthode « stored » (sans compression) : les PNG sont déjà compressés.
// ponytail: ZIP32 (≤ 4 Go, ≤ 65 535 fichiers), largement assez pour un .sketch ; ZIP64 si un jour ça dépasse.
public struct ZipWriter {
    private var body = Data()
    private var directory = Data()
    private var count: UInt16 = 0

    public init() {}

    public mutating func add(_ path: String, _ content: Data) {
        let name = Data(path.utf8)
        let crc = content.withUnsafeBytes { bytes in
            UInt32(crc32(0, bytes.bindMemory(to: Bytef.self).baseAddress, uInt(bytes.count)))
        }
        let size = UInt32(content.count)
        let offset = UInt32(body.count)
        let date: UInt16 = 0x21 // 1er janvier 1980 : pas de date significative dans un export

        body.append(le: UInt32(0x0403_4B50))
        body.append(le: UInt16(20)) // version nécessaire
        body.append(le: UInt16(0x0800)) // noms en UTF-8
        body.append(le: UInt16(0)) // stored
        body.append(le: UInt16(0))
        body.append(le: date)
        body.append(le: crc)
        body.append(le: size)
        body.append(le: size)
        body.append(le: UInt16(name.count))
        body.append(le: UInt16(0))
        body.append(name)
        body.append(content)

        directory.append(le: UInt32(0x0201_4B50))
        directory.append(le: UInt16(20)) // créé par
        directory.append(le: UInt16(20))
        directory.append(le: UInt16(0x0800))
        directory.append(le: UInt16(0))
        directory.append(le: UInt16(0))
        directory.append(le: date)
        directory.append(le: crc)
        directory.append(le: size)
        directory.append(le: size)
        directory.append(le: UInt16(name.count))
        directory.append(le: UInt16(0)) // extra
        directory.append(le: UInt16(0)) // commentaire
        directory.append(le: UInt16(0)) // disque
        directory.append(le: UInt16(0)) // attributs internes
        directory.append(le: UInt32(0)) // attributs externes
        directory.append(le: offset)
        directory.append(name)
        count += 1
    }

    public func finish() -> Data {
        var archive = body
        archive.append(directory)
        archive.append(le: UInt32(0x0605_4B50))
        archive.append(le: UInt16(0))
        archive.append(le: UInt16(0))
        archive.append(le: count)
        archive.append(le: count)
        archive.append(le: UInt32(directory.count))
        archive.append(le: UInt32(body.count))
        archive.append(le: UInt16(0))
        return archive
    }
}

extension Data {
    mutating func append<T: FixedWidthInteger>(le value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
