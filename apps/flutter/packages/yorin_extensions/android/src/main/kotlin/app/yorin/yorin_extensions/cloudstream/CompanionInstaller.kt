package app.yorin.yorin_extensions.cloudstream

import java.io.File

/** Where the companion's own install stands (the stages native shows: Downloading, Installing). */
enum class InstallStage(val wire: String) { DOWNLOADING("downloading"), INSTALLING("installing") }

/** What an install ended in; [error] is a code Dart turns into text. */
data class InstallOutcome(val ok: Boolean, val error: String? = null)

/**
 * Downloads the companion, checks it is signed with Yorin's own key and hands it to Android's installer like an
 * extension (native `CloudStreamCompanion.installCompanion`), then waits for it to appear. Everything the device does
 * is behind a function, so the steps are tested with fakes.
 */
class CompanionInstaller(
    private val download: (url: String, into: File) -> Unit,
    private val archiveSigners: (File) -> List<String>?,
    private val ownSigners: () -> Set<String>,
    private val handToSystem: (apk: File, pkg: String) -> Unit,
    private val isInstalled: (pkg: String) -> Boolean,
    private val pause: (millis: Long) -> Unit = { Thread.sleep(it) },
    private val now: () -> Long = System::currentTimeMillis,
    private val waitMillis: Long = 5 * 60_000L,
    private val pollMillis: Long = 500L,
) {
    fun install(nightly: Boolean, workDir: File, stage: (InstallStage) -> Unit): InstallOutcome {
        val pkg = CloudStreamContract.packageName(nightly)
        if (isInstalled(pkg)) return InstallOutcome(true)
        workDir.mkdirs()
        val apk = File(workDir, "$pkg.apk")
        try {
            stage(InstallStage.DOWNLOADING)
            try {
                download(CloudStreamContract.apkUrl(nightly), apk)
            } catch (e: Exception) {
                return InstallOutcome(false, "download")
            }
            val signers = archiveSigners(apk)
            if (signers == null) return InstallOutcome(false, "malformed")
            if (!CompanionSigning.accepts(signers, ownSigners())) return InstallOutcome(false, "untrusted")
            stage(InstallStage.INSTALLING)
            try {
                handToSystem(apk, pkg)
            } catch (e: Exception) {
                return InstallOutcome(false, "install")
            }
            val deadline = now() + waitMillis
            while (now() < deadline) {
                if (isInstalled(pkg)) return InstallOutcome(true)
                pause(pollMillis)
            }
            return InstallOutcome(isInstalled(pkg), "timeout")
        } finally {
            apk.delete()
        }
    }
}
