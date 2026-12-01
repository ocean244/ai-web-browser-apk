package com.ocean244.triads24u

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        val tvOutput = findViewById<TextView>(R.id.tvOutput)
        val btnRefresh = findViewById<Button>(R.id.btnRefresh)
        val btnDownloadApk = findViewById<Button>(R.id.btnDownloadApk)

        fun loadState() {
            val sharedBase = Environment.getExternalStorageDirectory()
            val filesToCheck = listOf(
                "AI-Triad-Logs/out/live_status.json",
                "AI-Triad-Logs/out/latest_final.md",
                "AI-Triad-Logs/logs/apk_pipeline_v6.log",
                "AI-Triad-Logs/logs/apk_pipeline_v5.log"
            )

            val sb = StringBuilder()
            sb.append("Model: ${Build.MODEL} (${Build.DEVICE}) | Android ${Build.VERSION.RELEASE}\n")
            sb.append("ABI: ${Build.SUPPORTED_ABIS.joinToString()}\n")
            sb.append("Repo: https://github.com/ocean244/ai-web-browser-apk\n\n")

            var foundAny = false
            for (rel in filesToCheck) {
                val f = File(sharedBase, rel)
                if (f.exists() && f.length() > 0L) {
                    foundAny = true
                    sb.append("--- $rel (${f.length()} B) ---\n")
                    sb.append(f.readText().takeLast(1800)).append("\n\n")
                }
            }
            if (!foundAny) {
                sb.append("Brak aktywnych logów w /sdcard/AI-Triad-Logs/. Uruchom skrypt w Termux.")
            }
            tvOutput.text = sb.toString()
        }

        btnRefresh.setOnClickListener { loadState() }

        btnDownloadApk.setOnClickListener {
            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val uri = Uri.parse("https://github.com/ocean244/ai-web-browser-apk/releases/download/triad-s24u-v1.0.0/TriadS24U-SM-S928B-debug.apk")
            val req = DownloadManager.Request(uri)
                .setTitle("Triad S24U APK")
                .setDescription("Pobieranie TriadS24U-SM-S928B-debug.apk")
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, "TriadS24U-SM-S928B-debug.apk")
            dm.enqueue(req)
            tvOutput.text = "Kolejkowanie pobierania do /sdcard/Download/TriadS24U-SM-S928B-debug.apk"
        }

        loadState()
    }
}
