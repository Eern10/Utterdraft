package com.eern10.skilltype.android

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONArray

class MainActivity : Activity() {
    private val prefs by lazy { getSharedPreferences("skilltype", MODE_PRIVATE) }
    private var recognizer: SpeechRecognizer? = null
    private var waiting = false
    private var transcript = ""
    private var message = "Tap Start dictation when you’re ready."
    private lateinit var action: Button
    private lateinit var status: TextView

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        transcript = state?.getString("draft").orEmpty()
        show()
    }

    override fun onSaveInstanceState(state: Bundle) {
        state.putString("draft", transcript)
        super.onSaveInstanceState(state)
    }

    private fun show() {
        val dark = prefs.getBoolean("dark", false)
        val ink = Color.parseColor(if (dark) "#F4F6F3" else "#182522")
        val teal = Color.parseColor(if (dark) "#79E1CF" else "#00665B")
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            setBackgroundColor(Color.parseColor(if (dark) "#121A18" else "#FAF8F2"))
        }
        val scroll = ScrollView(this).apply {
            addView(root)
            setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                insets
            }
        }
        window.decorView.systemUiVisibility =
            if (dark) 0 else android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or
                android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        setContentView(scroll)
        fun label(value: String, size: Float) = TextView(this).apply {
            text = value
            textSize = size
            setTextColor(ink)
            setPadding(0, dp(10), 0, dp(10))
            root.addView(this)
        }
        fun button(title: String, click: () -> Unit) = Button(this).apply {
            text = title
            isAllCaps = false
            setOnClickListener { click() }
            root.addView(this)
        }
        button(if (dark) "☀  Light mode" else "☾  Dark mode") {
            prefs.edit().putBoolean("dark", !dark).apply()
            show()
        }.gravity = Gravity.END or Gravity.CENTER_VERTICAL
        label("SkillType", 36f)
        label("Local dictation", 18f)
        action = button("Start dictation") {
            if (recognizer != null) {
                waiting = true
                message = "Finishing…"
                refresh()
                recognizer?.stopListening()
            } else if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED) {
                startDictation()
            } else {
                requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
            }
        }.apply {
            backgroundTintList = ColorStateList.valueOf(teal)
            setTextColor(if (dark) Color.BLACK else Color.WHITE)
        }
        status = label(message, 15f)
        label("Transcript", 22f)
        label(transcript.ifBlank { "Your transcript will appear here." }, 17f)
        button("Copy transcript") { copy(transcript) }.isEnabled = transcript.isNotBlank()
        button("Save to History") {
            val previous = history().filter { it != transcript }
            val next = JSONArray()
            (listOf(transcript) + previous).take(30).forEach { next.put(it) }
            prefs.edit().putString("history", next.toString()).apply()
            message = "Saved on this device."
            show()
        }.isEnabled = transcript.isNotBlank()
        label("History", 22f)
        val entries = history()
        if (entries.isEmpty()) label("Nothing saved yet.", 15f)
        entries.forEach { item ->
            label(item, 16f)
            button("Copy saved transcript") { copy(item) }
        }
        refresh()
    }

    private fun history(): List<String> = runCatching {
        val data = JSONArray(prefs.getString("history", "[]") ?: "[]")
        List(data.length()) { data.getString(it) }
    }.getOrDefault(emptyList())

    private fun copy(value: String) {
        if (value.isNotBlank()) {
            val clipboard = getSystemService(ClipboardManager::class.java) ?: return
            clipboard.setPrimaryClip(ClipData.newPlainText("SkillType transcript", value))
            message = "Copied."
            refresh()
        }
    }

    private fun refresh() {
        action.text = if (recognizer == null) "Start dictation" else "Stop dictation"
        action.isEnabled = !waiting
        status.text = message
    }

    private fun startDictation() {
        if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            finishDictation("On-device speech recognition isn’t available on this phone.")
            return
        }
        try {
            val current = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
            recognizer = current
            current.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(data: Bundle?) {
                    if (recognizer === current && !waiting) {
                        message = "Listening…"
                        refresh()
                    }
                }
                override fun onBeginningOfSpeech() = Unit
                override fun onRmsChanged(level: Float) = Unit
                override fun onBufferReceived(buffer: ByteArray?) = Unit
                override fun onEndOfSpeech() {
                    if (recognizer === current) {
                        waiting = true
                        message = "Finishing…"
                        refresh()
                    }
                }
                override fun onError(error: Int) {
                    if (recognizer !== current) return
                    val detail = when (error) {
                        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                            "No speech recognized. Your previous transcript is unchanged."
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                            "The phone’s current language is unavailable for offline dictation."
                        else -> "On-device dictation stopped (error $error). Tap Start to retry."
                    }
                    finishDictation(detail)
                }
                override fun onResults(results: Bundle?) {
                    if (recognizer !== current) return
                    val result = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull()?.trim().orEmpty()
                    if (result.isNotBlank()) transcript = result
                    finishDictation(if (result.isBlank()) "No transcript received." else "Ready to copy or save.")
                }
                override fun onPartialResults(results: Bundle?) = Unit
                override fun onEvent(type: Int, data: Bundle?) = Unit
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
            }
            message = "Starting microphone…"
            refresh()
            current.startListening(intent)
        } catch (_: RuntimeException) {
            finishDictation("Couldn’t start on-device dictation.")
        }
    }

    private fun finishDictation(newMessage: String) {
        val old = recognizer
        recognizer = null
        waiting = false
        old?.destroy()
        message = newMessage
        show()
    }

    override fun onRequestPermissionsResult(request: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(request, permissions, results)
        if (request != 1) return
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED && recognizer == null) {
            startDictation()
        } else {
            message = "Microphone access is needed to start dictation."
            refresh()
        }
    }

    override fun onStop() {
        super.onStop()
        if (recognizer != null) finishDictation("Dictation stopped when you left the app.")
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density + 0.5f).toInt()
}
