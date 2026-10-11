package com.kohane.music

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {

    private var lyricoChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        lyricoChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_EDIT_TAGS -> {
                        val filePath = call.argument<String>("filePath")

                        if (filePath.isNullOrBlank()) {
                            result.error(
                                "INVALID_ARGUMENT",
                                "filePath 不能为空",
                                null,
                            )
                            return@setMethodCallHandler
                        }

                        result.success(openLyricoEditor(filePath))
                    }

                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        lyricoChannel?.setMethodCallHandler(null)
        lyricoChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * 打开 Lyrico 的单曲编辑页（外部编辑接入）。
     *
     * 严格按 Lyrico 官方接入文档实现：
     * 直接 startActivity，捕获 ActivityNotFoundException，
     * 不使用 resolveActivity 预探测——
     * Android 11+ 包可见性机制下，查询接口在个别机型上
     * 即使显式指定包名也可能返回错误结果。
     *
     * 流程：
     * 1. 绝对路径 -> FileProvider content:// URI
     * 2. 优先使用 release 包名拉起，ActivityNotFoundException 时退回 debug 包名
     * 3. 两个包都找不到时才报告 not_installed
     *
     * 返回 Map：
     * - result = "launched"      成功拉起 Lyrico
     * - result = "not_installed" 设备未安装 Lyrico（release / debug 都没有）
     * - result = "error"         其他错误，message 为原因
     */
    private fun openLyricoEditor(filePath: String): Map<String, String> {
        val file = File(filePath)

        if (!file.exists()) {
            return mapOf("result" to "error", "message" to "音频文件不存在")
        }

        if (!file.canRead() || !file.canWrite()) {
            return mapOf("result" to "error", "message" to "音频文件不可读写")
        }

        return try {
            // 绝对路径 -> content:// URI。
            //
            // 注意：
            // FileProvider 指向的是原始音频文件，
            // Lyrico 写入的就是播放器使用的同一个文件。
            val audioUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )

            try {
                startActivity(buildLyricoIntent(audioUri, LYRICO_PACKAGE))
            } catch (e: ActivityNotFoundException) {
                // release 包未安装，尝试 debug 包。
                try {
                    startActivity(buildLyricoIntent(audioUri, LYRICO_DEBUG_PACKAGE))
                } catch (e2: ActivityNotFoundException) {
                    return mapOf("result" to "not_installed")
                }
            }

            mapOf("result" to "launched")
        } catch (e: Exception) {
            // SecurityException 等其他异常会走到这里，
            // message 里能看到真实原因，方便定位问题。
            mapOf("result" to "error", "message" to (e.message ?: "未知错误"))
        }
    }

    /**
     * 按 Lyrico 外部编辑协议构造 Intent。
     *
     * 协议要求：
     * - Action: com.lonx.lyrico.action.EDIT_TAG
     * - 指定包名（release / debug）
     * - data + type: audio/(在这里加个空格就行了)*
     * - 附带 ClipData（部分 ROM 依赖它完成 URI 授权）
     * - READ / WRITE URI 授权
     */
    private fun buildLyricoIntent(audioUri: Uri, packageName: String): Intent {
        return Intent(LYRICO_EDIT_ACTION).apply {
            setPackage(packageName)
            setDataAndType(audioUri, "audio/*")

            clipData = ClipData.newRawUri("audio", audioUri)

            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        }
    }

    companion object {
        private const val CHANNEL = "kohane/lyrico"
        private const val METHOD_EDIT_TAGS = "editTags"

        private const val LYRICO_EDIT_ACTION = "com.lonx.lyrico.action.EDIT_TAG"
        private const val LYRICO_PACKAGE = "com.lonx.lyrico"
        private const val LYRICO_DEBUG_PACKAGE = "com.lonx.lyrico.debug"
    }
}