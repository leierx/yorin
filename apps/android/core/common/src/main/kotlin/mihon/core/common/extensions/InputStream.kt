package mihon.core.common.extensions

import java.io.ByteArrayOutputStream
import java.io.InputStream

/** Reads up to [limit] bytes without using `InputStream.readNBytes` (API 33+). */
fun InputStream.readAtMost(limit: Int): ByteArray {
    require(limit >= 0) { "limit must be non-negative: $limit" }
    if (limit == 0) return ByteArray(0)
    val chunkSize = minOf(limit, DEFAULT_BUFFER_SIZE)
    val out = ByteArrayOutputStream(chunkSize)
    val buf = ByteArray(chunkSize)
    var remaining = limit
    while (remaining > 0) {
        val n = read(buf, 0, minOf(buf.size, remaining))
        if (n < 0) break
        out.write(buf, 0, n)
        remaining -= n
    }
    return out.toByteArray()
}
