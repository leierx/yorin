package mihon.core.common.extensions

import io.kotest.matchers.shouldBe
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.io.ByteArrayInputStream
import java.io.InputStream

class InputStreamTest {

    @Test
    fun `reads up to limit and stops`() {
        val stream = ByteArrayInputStream("abcdef".toByteArray())

        stream.readAtMost(4).decodeToString() shouldBe "abcd"
        stream.readBytes().decodeToString() shouldBe "ef"
    }

    @Test
    fun `returns all bytes when stream is shorter than limit`() {
        ByteArrayInputStream("abc".toByteArray()).readAtMost(10).decodeToString() shouldBe "abc"
        ByteArrayInputStream(ByteArray(0)).readAtMost(10) shouldBe ByteArray(0)
    }

    @Test
    fun `returns empty array for zero limit`() {
        val stream = ByteArrayInputStream("abc".toByteArray())

        stream.readAtMost(0) shouldBe ByteArray(0)
        stream.readBytes().decodeToString() shouldBe "abc"
    }

    @Test
    fun `rejects negative limit`() {
        val stream = ByteArrayInputStream("abc".toByteArray())

        assertThrows<IllegalArgumentException> { stream.readAtMost(-1) }
        stream.readBytes().decodeToString() shouldBe "abc"
    }

    @Test
    fun `handles short reads across chunks`() {
        val data = ByteArray(10_000) { (it % 251).toByte() }
        val trickle = object : InputStream() {
            private var pos = 0

            override fun read(): Int = if (pos < data.size) data[pos++].toInt() and 0xff else -1

            override fun read(b: ByteArray, off: Int, len: Int): Int {
                if (pos >= data.size) return -1
                val count = minOf(len, 7, data.size - pos)
                System.arraycopy(data, pos, b, off, count)
                pos += count
                return count
            }
        }

        trickle.readAtMost(9_000) shouldBe data.copyOf(9_000)
    }
}
