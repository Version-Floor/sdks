package dev.versionfloor

import java.io.ByteArrayOutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

/** One received request. Header names are lower case. */
class Hit(val at: Long, val path: String, val query: String, val headers: Map<String, String>)

class Reply(val status: Int, val body: ByteArray = ByteArray(0), val headers: Map<String, String> = emptyMap())

/**
 * A tiny HTTP/1.1 server on a loopback `ServerSocket`. The JDK `HttpServer` is not visible to
 * Android unit-test compilation (the android.jar boot classpath hides `com.sun.*`).
 */
class LoopbackServer(private val handler: (Hit, Int) -> Reply) {
    private val socket = ServerSocket(0, 50, InetAddress.getLoopbackAddress())
    private val pool = Executors.newCachedThreadPool()
    val hits = CopyOnWriteArrayList<Hit>()
    val port: Int get() = socket.localPort
    val baseUrl: String get() = "http://127.0.0.1:$port"

    init {
        pool.execute {
            while (!socket.isClosed) {
                val client = try { socket.accept() } catch (_: Exception) { break }
                pool.execute { serve(client) }
            }
        }
    }

    private fun serve(client: Socket) {
        client.use {
            val input = it.getInputStream()
            val head = ByteArrayOutputStream()
            var tail = 0
            while (tail != 0x0d0a0d0a) {
                val b = input.read()
                if (b < 0) return
                head.write(b)
                tail = (tail shl 8) or b
            }
            val lines = head.toString("ISO-8859-1").split("\r\n").filter { l -> l.isNotEmpty() }
            val target = lines[0].split(" ")[1]
            val headers = lines.drop(1).associate { l -> l.substringBefore(":").lowercase() to l.substringAfter(":").trim() }
            val hit = Hit(System.nanoTime() / 1_000_000, target.substringBefore("?"), target.substringAfter("?", ""), headers)
            hits += hit
            val reply = handler(hit, hits.size)
            val out = it.getOutputStream()
            val extra = reply.headers.entries.joinToString("") { (k, v) -> "$k: $v\r\n" }
            out.write("HTTP/1.1 ${reply.status} X\r\nContent-Length: ${reply.body.size}\r\n${extra}Connection: close\r\n\r\n".toByteArray())
            out.write(reply.body)
            out.flush()
        }
    }

    fun stop() {
        socket.close()
        pool.shutdownNow()
    }
}
