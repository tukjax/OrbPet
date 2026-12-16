package com.orbpet.android.core

import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.util.zip.CRC32
import java.util.zip.Deflater

object TestPngWriter {
    /**
     * Writes a valid RGBA PNG of size width x height with transparent background,
     * useful for pure-JVM tests without ImageIO or Android Bitmap.
     */
    fun writeValidPng(file: File, width: Int, height: Int) {
        file.parentFile?.mkdirs()
        val baos = ByteArrayOutputStream()
        val dos = DataOutputStream(baos)
        dos.write(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A))

        // IHDR
        val ihdr = ByteArrayOutputStream()
        DataOutputStream(ihdr).use {
            it.writeInt(width)
            it.writeInt(height)
            it.writeByte(8) // bit depth
            it.writeByte(6) // color type RGBA
            it.writeByte(0)
            it.writeByte(0)
            it.writeByte(0)
        }
        writeChunk(dos, "IHDR", ihdr.toByteArray())

        // IDAT (single scanline filter=0 + zeroed RGBA pixels, compressed)
        val raw = ByteArray((1 + width * 4) * height)
        val deflater = Deflater()
        deflater.setInput(raw)
        deflater.finish()
        val idat = ByteArrayOutputStream()
        val buf = ByteArray(1024)
        while (!deflater.finished()) {
            val n = deflater.deflate(buf)
            idat.write(buf, 0, n)
        }
        deflater.end()
        writeChunk(dos, "IDAT", idat.toByteArray())

        // IEND
        writeChunk(dos, "IEND", ByteArray(0))
        file.writeBytes(baos.toByteArray())
    }

    private fun writeChunk(dos: DataOutputStream, type: String, data: ByteArray) {
        dos.writeInt(data.size)
        val typeBytes = type.toByteArray(Charsets.US_ASCII)
        dos.write(typeBytes)
        dos.write(data)
        val crc = CRC32()
        crc.update(typeBytes)
        crc.update(data)
        dos.writeInt(crc.value.toInt())
    }
}
