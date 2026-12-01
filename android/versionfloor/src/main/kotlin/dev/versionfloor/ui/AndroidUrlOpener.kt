package dev.versionfloor.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import dev.versionfloor.UrlOpener

/** Opens URLs with `ACTION_VIEW`; a Play URL goes to `market://` first. */
internal class AndroidUrlOpener(private val context: Context) : UrlOpener {
    override fun open(url: String): Boolean {
        val uri = Uri.parse(url)
        playPackage(uri)?.let { id ->
            val market = Uri.Builder().scheme("market").authority("details").appendQueryParameter("id", id).build()
            if (start(market)) return true
        }
        return start(uri)
    }

    private fun start(uri: Uri): Boolean = try {
        context.startActivity(Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    private fun playPackage(uri: Uri): String? {
        if (uri.scheme != "https" || uri.host != "play.google.com" || uri.path != "/store/apps/details") return null
        return uri.getQueryParameter("id")?.takeIf { it.isNotEmpty() }
    }
}
