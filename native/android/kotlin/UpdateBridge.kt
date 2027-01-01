package pl.personalassistant.personal_assistant

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.lifecycle.Lifecycle
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

// No silent installs and no external-storage permission. Only a verified APK
// inside our dedicated cache can be shared with the Android package installer.
class UpdateFileProvider : FileProvider()

object UpdateBridge {
    @Suppress("DEPRECATION")
    private fun code(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    fun info(c: Context): Map<String, Any> {
        val installed = c.packageManager.getPackageInfo(c.packageName, 0)
        return mapOf("version" to (installed.versionName ?: ""), "code" to code(installed))
    }

    fun wifi(c: Context): Boolean {
        val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
        return caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    fun canInstall(c: Context): Boolean =
        Build.VERSION.SDK_INT < 26 || c.packageManager.canRequestPackageInstalls()

    fun permission(activity: MainActivity) {
        if (Build.VERSION.SDK_INT >= 26 && !canInstall(activity)) {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + activity.packageName)))
        }
    }

    private fun sha(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it.toInt() and 255) }

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return signatures?.map { sha(MessageDigest.getInstance("SHA-256").digest(it.toByteArray())) }?.toSet() ?: emptySet()
    }

    @Suppress("DEPRECATION")
    private fun verify(c: Context, args: Map<*, *>): File {
        val expectedCode = (args["code"] as? Number)?.toLong() ?: error("Brak numeru kompilacji.")
        val expectedVersion = args["version"] as? String ?: error("Brak wersji.")
        val digest = args["digest"] as? String ?: error("Brak sumy kontrolnej.")
        val bytes = (args["bytes"] as? Number)?.toLong() ?: error("Brak rozmiaru.")
        val name = args["filename"] as? String ?: error("Brak APK.")
        require(expectedCode in 1L..2100000000L && bytes in 1L..(300L*1024*1024) &&
            Regex("[a-f0-9]{64}").matches(digest) && name == "pa-$expectedCode-$digest.apk") { "Niepoprawne metadane aktualizacji." }
        val dir = File(c.cacheDir, "pa_updates").canonicalFile
        val file = File(dir, name).canonicalFile
        require(file.parentFile == dir && file.isFile && file.length() == bytes) { "Pakiet zniknął lub ma nieprawidłowy rozmiar." }
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buff = ByteArray(64*1024)
            while (true) { val n = input.read(buff); if (n < 0) break; md.update(buff,0,n) }
        }
        require(sha(md.digest()) == digest) { "Niezgodna suma SHA-256. Pobierz pakiet ponownie." }
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val pm = c.packageManager
        val installed = pm.getPackageInfo(c.packageName, flags)
        val candidate = pm.getPackageArchiveInfo(file.path, flags) ?: error("Nie można odczytać APK.")
        require(candidate.packageName == installed.packageName) { "APK należy do innej aplikacji." }
        require(code(candidate) == expectedCode && candidate.versionName == expectedVersion && expectedCode > code(installed)) {
            "APK ma niezgodną wersję lub jest starsze. Instalacja zablokowana."
        }
        val current = signers(installed)
        require(current.isNotEmpty() && current == signers(candidate)) {
            "Nie zgadza się podpis aplikacji. Użyj tego samego klucza co przy poprzedniej instalacji."
        }
        return file
    }

    fun install(activity: MainActivity, args: Map<*, *>, result: MethodChannel.Result) {
        if (!canInstall(activity)) { result.error("install", "Brak zgody Androida na instalację z tego źródła.", null); return }
        Thread {
            try {
                val file = verify(activity, args)
                activity.runOnUiThread {
                    try {
                        check(!activity.isFinishing && !activity.isDestroyed && activity.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) && canInstall(activity)) { "Wróć do aplikacji i ponów instalację." }
                        val uri = FileProvider.getUriForFile(activity, activity.packageName + ".updates", file)
                        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        intent.clipData = ClipData.newRawUri("APK", uri)
                        activity.startActivity(intent)
                        // This only means that the installer was opened, not that the app was updated.
                        result.success(null)
                    } catch (_: Exception) { result.error("install", "Nie udało się otworzyć instalatora Androida.", null) }
                }
            } catch (e: Exception) {
                val msg = if (e is IllegalArgumentException || e is IllegalStateException) e.message else null
                activity.runOnUiThread { result.error("install", msg ?: "Nie udało się zweryfikować APK.", null) }
            }
        }.start()
    }

    fun notice(c: Context, version: String): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel("app_updates", "Aktualizacje aplikacji", NotificationManager.IMPORTANCE_DEFAULT))
            if (nm.getNotificationChannel("app_updates")?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c,"app_updates") else Notification.Builder(c)
        nm.notify("pa_update", 1, b.setSmallIcon(R.drawable.ic_reminder)
            .setContentTitle("Personal Assistant – aktualizacja")
            .setContentText("Dostępna wersja $version. Otwórz ustawienia aktualizacji.")
            .setContentIntent(NativeData.open(c)).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).build())
        return true
    }
}
