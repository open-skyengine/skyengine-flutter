package cn.jysafe.skyengine

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.util.Log
import java.io.File

/** Tells the next launch how this process ended. */
object CrashDiagnostics {
    private const val TAG = "SkyEngine"
    private const val JAVA_CRASH_FILE_NAME = "java_crash.txt"

    // ApplicationExitInfo.REASON_CRASH, which needs API 30.
    private const val REASON_CRASH = 4

    private var installed = false

    /** Android keeps no stack trace of a Java crash, so save it before the process dies. */
    fun install(context: Context) {
        if (installed) return
        installed = true
        val file = javaCrashFile(context)
        val next = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                file.writeText("thread: ${thread.name}\n${Log.getStackTraceString(error)}")
            } catch (writeError: Exception) {
                Log.e(TAG, "Failed to save the crash", writeError)
            }
            next?.uncaughtException(thread, error)
        }
    }

    /** Returns the latest exit after [after], or null when there is none. */
    fun lastExit(context: Context, after: Long): Map<String, Any?>? {
        val crashFile = javaCrashFile(context)
        val crashTime = crashFile.lastModified()
        val crashTrace = if (crashFile.exists()) crashFile.readBytes() else null
        crashFile.delete()

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            if (crashTrace == null) return null
            return mapOf(
                "reason" to REASON_CRASH,
                "status" to 0,
                "timestamp" to crashTime,
                "trace" to crashTrace,
            )
        }

        val exit = context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(null, 0, 1)
            .firstOrNull()
            ?.takeIf { it.timestamp > after }
            ?: return null
        return mapOf(
            "reason" to exit.reason,
            "status" to exit.status,
            "timestamp" to exit.timestamp,
            "description" to exit.description,
            "trace" to if (exit.reason == REASON_CRASH) crashTrace else readTrace(exit),
        )
    }

    fun deviceInfo(): String =
        "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}), " +
            "${Build.MANUFACTURER} ${Build.MODEL}"

    private fun readTrace(exit: ApplicationExitInfo): ByteArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        return try {
            exit.traceInputStream?.use { it.readBytes() }
        } catch (error: Exception) {
            Log.w(TAG, "Failed to read the exit trace", error)
            null
        }
    }

    private fun javaCrashFile(context: Context) = File(context.filesDir, JAVA_CRASH_FILE_NAME)
}
