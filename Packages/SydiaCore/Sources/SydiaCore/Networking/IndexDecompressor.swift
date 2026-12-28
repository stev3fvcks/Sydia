import Compression
import Foundation
import zlib

/// Decompresses APT index payloads.
///
/// Supported containers (all decoded with system frameworks, no third-party
/// code): gzip via zlib, xz via Apple's Compression framework (LZMA2), and
/// uncompressed payloads. bzip2/zstd indexes are skipped by the repository
/// client in favour of one of the supported formats listed in `Release`.
public enum IndexDecompressor {
    public enum Format: Sendable, Equatable {
        case gzip
        case xz
        case identity
    }

    public static func format(forPath path: String) -> Format {
        let lowercased = path.lowercased()
        if lowercased.hasSuffix(".gz") { return .gzip }
        if lowercased.hasSuffix(".xz") { return .xz }
        return .identity
    }

    public static func decompress(_ data: Data, path: String) throws -> Data {
        switch format(forPath: path) {
        case .gzip:
            return try gunzip(data)
        case .xz:
            return try unxz(data)
        case .identity:
            return data
        }
    }

    // MARK: - gzip (zlib, windowBits 15 + 16 selects gzip wrapping)

    static func gunzip(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }

        var stream = z_stream()
        let initStatus = inflateInit2_(&stream, 15 + 16, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else {
            throw RepositoryError.decompressionFailed("gzip stream (code \(initStatus))")
        }
        defer { inflateEnd(&stream) }

        let chunkSize = 64 * 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { buffer.deallocate() }
        var output = Data()

        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) throws in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(data.count)

            var finished = false
            while !finished {
                stream.next_out = buffer
                stream.avail_out = uInt(chunkSize)
                let status = inflate(&stream, Z_NO_FLUSH)
                guard status == Z_OK || status == Z_STREAM_END else {
                    throw RepositoryError.decompressionFailed("gzip data (code \(status))")
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(buffer, count: produced)
                }
                if status == Z_STREAM_END {
                    finished = true
                } else if produced == 0 && stream.avail_in == 0 {
                    throw RepositoryError.decompressionFailed("gzip data (truncated)")
                }
            }
        }
        return output
    }

    // MARK: - xz (Compression framework, LZMA2 in an .xz container)

    static func unxz(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }

        let chunkSize = 64 * 1024
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { destination.deallocate() }

        var stream = compression_stream(
            dst_ptr: destination,
            dst_size: chunkSize,
            src_ptr: UnsafePointer<UInt8>(bitPattern: 1)!,
            src_size: 0,
            state: nil
        )
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_LZMA) == COMPRESSION_STATUS_OK else {
            throw RepositoryError.decompressionFailed("xz stream")
        }
        defer { compression_stream_destroy(&stream) }

        var output = Data()
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) throws in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            stream.src_ptr = base
            stream.src_size = data.count

            var finished = false
            while !finished {
                stream.dst_ptr = destination
                stream.dst_size = chunkSize
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = chunkSize - stream.dst_size
                if produced > 0 {
                    output.append(destination, count: produced)
                }
                switch status {
                case COMPRESSION_STATUS_OK:
                    if produced == 0 && stream.src_size == 0 {
                        throw RepositoryError.decompressionFailed("xz data (truncated)")
                    }
                case COMPRESSION_STATUS_END:
                    finished = true
                default:
                    throw RepositoryError.decompressionFailed("xz data")
                }
            }
        }
        return output
    }
}
