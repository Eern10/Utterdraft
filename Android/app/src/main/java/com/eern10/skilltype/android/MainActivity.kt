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

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.view.View
import android.widget.EditText
import android.widget.FrameLayout

class MainActivity : Activity() {
    private enum class Page { Home, Dictation, History, Meetings, Tools, Notes, Scratchpad, Dictionary, Snippets, Style, Transforms, Insights, Keyboard }
    private val prefs by lazy { getSharedPreferences("skilltype", MODE_PRIVATE) }
    private var recognizer: SpeechRecognizer? = null
    private var waiting = false
    private var transcript = ""
    private var modelDownloader: SpeechRecognizer? = null
    private var transformText = ""
    private var page = Page.Home
    private val backStack = mutableListOf<Page>()
    private var message = "Tap Start dictation when you’re ready."
    private lateinit var action: Button
    private lateinit var status: TextView
    private lateinit var screen: FrameLayout
    private lateinit var content: LinearLayout
    private val night = Color.rgb(13,25,24)
    private val paper = Color.rgb(247,245,239)
    private val forest = Color.rgb(21,37,34)
    private val teal = Color.rgb(8,102,90)
    private val mint = Color.rgb(221,241,232)
    private val dark get() = when(prefs.getString("appearance", null)) {
        "Dark" -> true
        "Light" -> false
        else -> if(prefs.contains("dark")) prefs.getBoolean("dark", false)
        else (resources.configuration.uiMode and 0x30) == 0x20
    }
    private val ink get() = if (dark) Color.rgb(244,248,246) else forest
    private val accent get() = if (dark) mint else teal
    private val muted get() = if (dark) Color.rgb(180,202,194) else Color.rgb(79,101,94)
    private val surface get() = if (dark) night else paper
    private val card get() = if (dark) Color.rgb(29,47,43) else Color.WHITE

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        transcript = state?.getString("draft").orEmpty()
        page = state?.getString("page")?.let { runCatching { Page.valueOf(it) }.getOrNull() } ?: Page.Home
        state?.getStringArrayList("backStack")?.mapNotNullTo(backStack) { name ->
            runCatching { Page.valueOf(name) }.getOrNull()
        }
        show()
        if (state == null && android.animation.ValueAnimator.areAnimatorsEnabled() && !intent.getBooleanExtra("skipIntro",false)) intro()
    }
    override fun onSaveInstanceState(state: Bundle) {
        state.putString("draft", transcript)
        state.putString("page", page.name)
        state.putStringArrayList("backStack", ArrayList(backStack.map { it.name }))
        super.onSaveInstanceState(state)
    }
    @Deprecated("Legacy back preserved for Android 12")
    override fun onBackPressed() {
        if (page == Page.Home) super.onBackPressed() else navigateBack()
    }

    private var backRegistered = false
    private val systemBack by lazy { android.window.OnBackInvokedCallback { navigateBack() } }

    private fun syncSystemBack() {
        if (android.os.Build.VERSION.SDK_INT < 33) return
        val needsCallback = page != Page.Home
        if (needsCallback == backRegistered) return
        if (needsCallback) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, systemBack
            )
        } else {
            onBackInvokedDispatcher.unregisterOnBackInvokedCallback(systemBack)
        }
        backRegistered = needsCallback
    }

    private fun rounded(fill: Int, radius: Int) = GradientDrawable().apply {
        setColor(fill); cornerRadius = dp(radius).toFloat()
    }
    private fun pressable(fill: Int, radius: Int) = RippleDrawable(
        ColorStateList.valueOf(0x2278998c), rounded(fill,radius), null
    )
    private fun column() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
    private fun row() = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
    private fun text(value: String, size: Float, color: Int = ink, bold: Boolean = false) =
        TextView(this).apply {
            text = value; textSize = size; setTextColor(color)
            if (bold) typeface = Typeface.create("sans-serif", Typeface.BOLD)
        }
    private fun LinearLayout.add(view: View, top: Int = 0) = addView(view,
        LinearLayout.LayoutParams(-1,-2).apply { topMargin=dp(top) })
    private fun LinearLayout.pad(x: Int, y: Int) = setPadding(dp(x),dp(y),dp(x),dp(y))
    private fun pill(title: String, fill: Int, foreground: Int, height: Int = 48, run: () -> Unit) =
        Button(this).apply {
            text = title; isAllCaps = false; textSize = 15f; setTextColor(foreground)
            typeface = Typeface.create("sans-serif",Typeface.BOLD)
            background = pressable(fill,17); minHeight=dp(height); minimumHeight=dp(height)
            setPadding(dp(12),dp(7),dp(12),dp(7)); elevation=0f; stateListAnimator=null
            setOnClickListener { run() }
        }
    private fun mark(size: Int = 44) = object : View(this) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        init { layoutParams = LinearLayout.LayoutParams(dp(size),dp(size)); importantForAccessibility=IMPORTANT_FOR_ACCESSIBILITY_NO }
        override fun onDraw(c: Canvas) {
            super.onDraw(c)
            paint.color = teal
            c.drawRoundRect(0f,0f,width.toFloat(),height.toFloat(),width*.30f,height*.30f,paint)
            paint.color = Color.WHITE
            val scale=width/44f
            for ((index, h) in listOf(9,16,24,16,9).withIndex()) {
                val x=(10.5f+index*5f)*scale; val top=(22-h/2f)*scale
                c.drawRoundRect(x,top,x+3*scale,top+h*scale,2*scale,2*scale,paint)
            }
        }
    }
    private fun heading(title: String, detail: String? = null) {
        content.add(text(title,32f,bold=true).apply { isAccessibilityHeading=true })
        if(detail != null) content.add(text(detail,15f,muted),5)
    }
    private fun feature(title: String, detail: String, highlighted: Boolean = false, run: () -> Unit) {
        val tile=row().apply {
            pad(16,12); minimumHeight=dp(70)
            background=pressable(if(highlighted) if(dark) Color.rgb(20,65,56) else mint else card,18)
            isFocusable=true; contentDescription="$title. $detail"; setOnClickListener { run() }
        }
        val labels=column().apply {
            add(text(title,16f,bold=true)); add(text(detail,13f,muted),3)
        }
        tile.addView(labels, LinearLayout.LayoutParams(0,-2,1f))
        tile.addView(text("›",23f,accent,true))
        content.add(tile,10)
    }
    private fun navigateBack() = showPage(backStack.removeLastOrNull() ?: Page.Home)

    private fun go(target: Page, tab: Boolean = false) {
        if (target == page) return
        if (tab || target == Page.Home) {
            backStack.clear()
        } else {
            backStack.add(page)
        }
        showPage(target)
    }

    private fun showPage(target: Page) {
        if (recognizer!=null && target!=Page.Dictation) {
            val previous=recognizer
            recognizer=null; waiting=false
            previous?.cancel(); previous?.destroy()
            message="Dictation stopped. Your last transcript is unchanged."
        }
        if(target==Page.Transforms && page!=Page.Transforms) transformText=transcript
        page=target
        show()
    }
    private fun show() {
        syncSystemBack()
        window.statusBarColor=Color.TRANSPARENT
        window.navigationBarColor=Color.TRANSPARENT
        screen=FrameLayout(this).apply { setBackgroundColor(surface) }
        val layout=column()
        val scroll=ScrollView(this).apply { isFillViewport=false; clipToPadding=false }
        content=column().apply { setPadding(dp(24),dp(14),dp(24),dp(24)) }
        scroll.addView(content)
        layout.addView(scroll,LinearLayout.LayoutParams(-1,0,1f))
        screen.addView(layout,FrameLayout.LayoutParams(-1,-1))
        screen.setOnApplyWindowInsetsListener { _, insets ->
            val bars=insets.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout())
            val keyboard=insets.getInsets(android.view.WindowInsets.Type.ime())
            layout.setPadding(bars.left,bars.top,bars.right,maxOf(bars.bottom,keyboard.bottom)); insets
        }
        setContentView(screen)
        val mask=android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
            android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.insetsController?.setSystemBarsAppearance(if(dark) 0 else mask,mask)
        when(page) {
            Page.Home -> home()
            Page.Dictation -> dictation()
            Page.History -> historyPage()
            Page.Meetings -> meetings()
            Page.Tools -> toolsPage()
            Page.Notes -> notesEditor("Notetaker", "Write or paste meeting notes.", "notes")
            Page.Scratchpad -> notesEditor("Scratchpad", "A place for thoughts you want to keep.", "scratchpad")
            Page.Dictionary -> notesEditor("Dictionary", "Save a name or phrase. Entries don’t change speech recognition yet.", "dictionary", "word", "words", "Name, word or phrase…")
            Page.Snippets -> notesEditor("Snippets", "Save reusable text and copy it when you need it.", "snippets", "snippet", "snippets", "Write a snippet…")
            Page.Style -> style()
            Page.Transforms -> transforms()
            Page.Insights -> insights()
            Page.Keyboard -> {
                heading("Keyboard","The Android typing keyboard isn’t available in this build.")
                content.add(text("Use Dictation → Copy, then paste into another app.",15f,muted),18)
            }
        }
        val active = when(page) {
            Page.Dictation -> Page.Home
            Page.Home,Page.History,Page.Meetings,Page.Tools -> page
            else -> Page.Tools
        }
        val bar=row().apply { setBackgroundColor(card); pad(7,4) }
        listOf(Triple(Page.Home,"⌂","Home"),Triple(Page.History,"◷","History"),
            Triple(Page.Meetings,"▣","Meetings"),Triple(Page.Tools,"▦","Tools")).forEach { (target, icon, label) ->
            val selected=target==active
            val tab=column().apply {
                gravity=Gravity.CENTER; minimumHeight=dp(55); isFocusable=true; isSelected=selected
                contentDescription=label
                background=pressable(if(selected) if(dark) Color.rgb(20,65,56) else mint else card,14)
                addView(text(icon,20f,if(selected) accent else muted,true))
                addView(text(label,12f,if(selected) accent else muted,selected))
                setOnClickListener { go(target, tab = true) }
            }
            bar.addView(tab, LinearLayout.LayoutParams(0,-2,1f).apply { leftMargin=dp(2);rightMargin=dp(2) })
        }
        layout.add(bar)
    }
    private fun home() {
        val header=row()
        header.addView(mark())
        header.addView(text("UtterDraft",23f,bold=true).apply { isAccessibilityHeading=true },
            LinearLayout.LayoutParams(0,-2,1f).apply { leftMargin=dp(12) })
        header.addView(pill(if(dark) "☀" else "☾",card,accent,44) {
            prefs.edit().putString("appearance",if(dark) "Light" else "Dark").remove("dark").apply(); show()
        }.apply { contentDescription=if(dark) "Switch to Light mode" else "Switch to Dark mode" },
            LinearLayout.LayoutParams(dp(48),dp(48)))
        content.add(header)
        val hero=column().apply {
            background=rounded(forest,24); pad(20,20)
            add(text("ON-DEVICE DICTATION",12f,mint,true).apply { letterSpacing=.10f })
            add(text("Say it.\nMake it yours.",36f,Color.WHITE,true),10)
            add(text("Turn a quick thought into editable text.",15f,mint),8)
            add(pill("Start dictation",mint,forest,54) { go(Page.Dictation) },17)
        }
        content.add(hero,21)
        content.add(text("Quick tools",20f,bold=true).apply { isAccessibilityHeading=true },21)
        feature("Notetaker","Write or review a meeting note.") { go(Page.Notes) }
        feature("Scratchpad","A place for thoughts you want to keep.") { go(Page.Scratchpad) }
        feature("Recent transcripts","Open History to review your saved text.",true) { go(Page.History) }
    }
    private fun dictation() {
        heading("Dictation","On-device speech recognition")
        action=pill("Start dictation",mint,forest,54) {
            if (recognizer != null) {
                waiting=true; message="Finishing…"; refresh(); recognizer?.stopListening()
            } else if (checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED) {
                startDictation()
            } else requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO),1)
        }
        content.add(pill("Language: ${currentSpeechLanguage().first}", card, ink) { chooseSpeechLanguage() }, 12)
        content.add(pill("Download offline language", card, ink) { downloadSpeechLanguage() }, 8)
        content.add(action, 15)
        status=text(message,15f,muted).apply { accessibilityLiveRegion=View.ACCESSIBILITY_LIVE_REGION_POLITE }
        content.add(status,12)
        val sheet=column().apply {
            pad(16,16); background=rounded(card,18)
            add(text("Transcript",20f,bold=true))
            add(text(transcript.ifBlank { "Your transcript will appear here." },17f).apply { setTextIsSelectable(true) },9)
        }
        content.add(sheet,20)
        content.add(pill("Copy transcript",card,ink) { copy(transcript) }.apply { isEnabled=transcript.isNotBlank() },12)
        content.add(pill("Save to History",card,ink) {
            val next=JSONArray()
            (listOf(transcript)+history().filter { it!=transcript }).take(30).forEach { next.put(it) }
            prefs.edit().putString("history", next.toString()).apply()
            message="Saved on this device."; refresh()
        }.apply { isEnabled=transcript.isNotBlank() },8)
        refresh()
    }
    private fun confirmDelete(noun: String, remove: () -> Unit) {
        android.app.AlertDialog.Builder(this)
            .setTitle("Delete $noun?")
            .setMessage("Only this entry will be removed from the saved list. This can’t be undone.")
            .setNegativeButton("Cancel", null)
            .setPositiveButton("Delete") { _, _ -> remove() }
            .show()
    }

    private fun historyPage() {
        heading("History","Transcripts saved on this phone.")
        val saved=history()
        if(saved.isEmpty()) feature("No transcripts yet","Save your first transcript from Dictation.") { go(Page.Dictation) }
        saved.forEach { value ->
            content.add(column().apply {
                pad(16,13); background=rounded(card,18)
                add(text(value,16f).apply { setTextIsSelectable(true) })
                add(pill("Copy",if(dark) forest else mint,accent) { copy(value); android.widget.Toast.makeText(this@MainActivity,"Copied",0).show() },8)
                add(pill("Delete transcript", card, ink) {
                    confirmDelete("transcript") {
                        prefs.edit().putString("history", JSONArray(history().filterNot { it == value }).toString()).apply()
                        show()
                    }
                }, 4)
            },12)
        }
    }
    private fun meetings() {
        heading("Meetings","Keep your meeting notes together.")
        feature("Meeting notes","Write, save or copy a note on this device.") { go(Page.Notes) }
        content.add(text("Calendar sync, meeting links and live capture aren’t available in this Android build.",14f,muted),15)
    }
    private fun toolsPage() {
        content.add(text("WORKSPACE",12f,accent,true).apply { letterSpacing=.10f })
        heading("Tools","Keep the extra features one tap away.")
        feature("Notetaker","Write or review a meeting note.") { go(Page.Notes) }
        feature("Scratchpad","A place for thoughts you want to keep.") { go(Page.Scratchpad) }
        feature("Dictionary","Save names and technical terms.") { go(Page.Dictionary) }
        feature("Snippets","Reuse text you type often.") { go(Page.Snippets) }
        feature("Style","Choose Light, Dark or System appearance.") { go(Page.Style) }
        feature("Transforms","Preview a change before copying it.") { go(Page.Transforms) }
        feature("Insights","See saved transcripts and word counts.") { go(Page.Insights) }
        feature("Keyboard","View keyboard availability.") { go(Page.Keyboard) }
    }
    private fun editor(initial: String, placeholder: String) = EditText(this).apply {
        setText(initial); hint=placeholder; textSize=16f; setTextColor(ink); setHintTextColor(muted)
        minLines=5; gravity=Gravity.TOP; inputType=android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE
        setPadding(dp(14),dp(12),dp(14),dp(12)); background=rounded(card,18)
    }
    private data class LocalNote(val id: String, val body: String)
    private data class NoteDraft(var id: String? = null, var body: String = "")
    private val drafts = mutableMapOf<String, NoteDraft>()

    private fun notesList(key: String): List<LocalNote> {
        val stored = prefs.getString("${key}_items", null)
        if (stored == null) {
            val legacy = prefs.getString(key, "").orEmpty()
            if (legacy.isBlank()) return emptyList()
            return if (key == "dictionary") {
                legacy.lineSequence().filter { it.isNotBlank() }.mapIndexed { n, line ->
                    LocalNote("original-$n", line)
                }.toList()
            } else listOf(LocalNote("original", legacy))
        }
        val array = JSONArray(stored)
        return (0 until array.length()).map { index ->
            val item = array.getJSONObject(index)
            LocalNote(item.getString("id"), item.getString("body"))
        }
    }

    private fun saveLocalItems(key: String, items: List<LocalNote>) {
        val array = JSONArray()
        items.forEach { array.put(org.json.JSONObject().put("id", it.id).put("body", it.body)) }
        prefs.edit().putString("${key}_items", array.toString()).remove(key).apply()
    }

    private fun notesEditor(title: String, detail: String, key: String,
        noun: String = "note", plural: String = "notes", placeholder: String = "Write a note…") {
        heading(title, detail)
        val draft = drafts.getOrPut(key) { NoteDraft() }
        val saved = notesList(key)
        content.add(text(if (draft.id == null) "New $noun" else "Edit saved $noun", 17f, bold = true), 15)
        val edit = editor(draft.body, placeholder)
        edit.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) { draft.body = s.toString() }
            override fun afterTextChanged(s: android.text.Editable?) = Unit
        })
        content.add(edit, 8)
        fun open(note: LocalNote?) {
            val original = saved.firstOrNull { it.id == draft.id }?.body.orEmpty()
            fun replaceDraft() {
                draft.id = note?.id
                draft.body = note?.body.orEmpty()
                show()
            }
            if (draft.body != original && draft.body.isNotBlank()) {
                android.app.AlertDialog.Builder(this)
                    .setMessage("You have unsaved changes to this $noun.")
                    .setNegativeButton("Keep editing", null)
                    .setPositiveButton("Discard changes") { _, _ -> replaceDraft() }
                    .show()
            } else replaceDraft()
        }
        content.add(pill(if (draft.id == null) "Save $noun" else "Save changes", mint, forest) {
            if (draft.body.isBlank()) {
                edit.error = "Add a $noun first."
                return@pill
            }
            val note = LocalNote(draft.id ?: java.util.UUID.randomUUID().toString(), draft.body)
            saveLocalItems(key, listOf(note) + saved.filterNot { it.id == note.id })
            draft.id = null; draft.body = ""
            android.widget.Toast.makeText(this, "Saved on this device", 0).show()
            show()
        }, 10)
        draft.id?.let { id ->
            content.add(pill("Delete $noun", card, ink) {
                confirmDelete(noun) {
                    saveLocalItems(key, notesList(key).filterNot { it.id == id })
                    draft.id = null; draft.body = ""
                    show()
                }
            }, 8)
            content.add(pill("New $noun", card, ink) { open(null) }, 8)
        }
        content.add(pill("Copy", card, ink) { if (draft.body.isNotBlank()) copy(draft.body) }, 8)
        content.add(text("Saved $plural (${saved.size})", 19f, bold = true), 20)
        if (saved.isEmpty()) content.add(text("Your $plural will appear here.", 15f, muted), 8)
        saved.forEach { note ->
            val titleLine = note.body.lineSequence().firstOrNull { it.isNotBlank() }?.trim().orEmpty()
            val label = if (titleLine.length > 60) titleLine.take(60) + "…" else titleLine
            feature(label, "Tap to open and edit", draft.id == note.id) { open(note) }
        }
    }

    private fun style() {
        heading("Style","Choose how UtterDraft looks on this phone.")
        listOf("Light","Dark","System").forEach { mode ->
            val current=prefs.getString("appearance",if(prefs.contains("dark")) if(dark) "Dark" else "Light" else "System")
            feature(mode,if(mode==current) "Selected" else "Switch to $mode",mode==current) {
                prefs.edit().putString("appearance",mode).remove("dark").apply(); show()
            }
        }
    }
    private fun transforms() {
        heading("Transforms","Review the preview before copying. The original stays unchanged.")
        val edit=editor(transformText,"Paste or type text")
        content.add(edit,14)
        val preview=text("No preview yet.",16f).apply {
            setTextIsSelectable(true); background=rounded(card,18); setPadding(dp(14),dp(10),dp(14),dp(10))
        }
        var result=""
        content.add(pill("Preview clean spacing",mint,forest) {
            result=edit.text.toString().lineSequence().joinToString("\n") { it.trim().replace(Regex("[\\t ]+")," ") }.trim()
            preview.text=result.ifBlank { "Nothing to transform." }
        },12)
        content.add(preview,12)
        content.add(pill("Copy preview",card,ink) { if (result.isNotBlank()) copy(result) },8)
        val savedResults = column()
        fun renderSaved() {
            savedResults.removeAllViews()
            val saved = notesList("transforms")
            savedResults.add(text("Saved results (${saved.size})", 19f, bold = true))
            if (saved.isEmpty()) savedResults.add(text("Saved previews will appear here.", 15f, muted), 8)
            saved.forEach { item ->
                val label = item.body.lineSequence().first().take(60)
                savedResults.add(pill(label, card, ink) {
                    result = item.body
                    preview.text = item.body
                    android.app.AlertDialog.Builder(this).setTitle("Saved result").setMessage(item.body)
                        .setNegativeButton("Close", null)
                        .setNeutralButton("Delete") { _, _ ->
                            confirmDelete("result") {
                                saveLocalItems("transforms", notesList("transforms").filterNot { it.id == item.id })
                                if (result == item.body) {
                                    result = ""
                                    preview.text = "No preview yet."
                                }
                                renderSaved()
                            }
                        }
                        .setPositiveButton("Copy") { _, _ -> copy(item.body) }.show()
                }, 8)
            }
        }
        content.add(pill("Save result", card, ink) {
            if (result.isBlank()) {
                preview.text = "Make a preview before saving."
                return@pill
            }
            val saved = notesList("transforms")
            if (saved.none { it.body == result }) {
                val item = LocalNote(java.util.UUID.randomUUID().toString(), result)
                saveLocalItems("transforms", listOf(item) + saved)
                renderSaved()
            }
            android.widget.Toast.makeText(this, "Saved on this device", 0).show()
        }, 8)
        content.add(savedResults, 20)
        renderSaved()
    }
    private fun insights() {
        heading("Insights","Based only on transcripts saved on this phone.")
        val saved=history()
        val words=saved.sumOf { value -> value.split(Regex("\\s+")).count { it.isNotBlank() } }
        content.add(text("${saved.size} saved transcripts\n$words words",22f,bold=true).apply {
            setPadding(dp(16),dp(14),dp(16),dp(14)); background=rounded(card,18)
        },16)
    }
    private fun intro() {
        val layer=FrameLayout(this).apply { setBackgroundColor(night); isClickable=true }
        val center=FrameLayout(this)
        val glow=View(this).apply {
            background=GradientDrawable().apply {
                setColors(intArrayOf(0x5508665a,0x0008665a)); gradientType=GradientDrawable.RADIAL_GRADIENT
                gradientRadius=dp(96).toFloat()
            }
        }
        center.addView(glow,FrameLayout.LayoutParams(dp(230),dp(230),Gravity.CENTER))
        val lockup=column().apply {
            gravity=Gravity.CENTER; importantForAccessibility=View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            addView(mark(63)); addView(text("UtterDraft",34f,Color.WHITE,true))
        }
        center.addView(lockup,FrameLayout.LayoutParams(-1,-2,Gravity.CENTER))
        layer.addView(center,FrameLayout.LayoutParams(-1,-1))
        val base=screen
        val underlying=base.getChildAt(0)
        underlying.importantForAccessibility=View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        var finished=false
        fun finish() {
            if(finished) return
            finished=true
            center.animate().cancel()
            layer.animate().alpha(0f).setDuration(220).withEndAction {
                base.removeView(layer); underlying.importantForAccessibility=View.IMPORTANT_FOR_ACCESSIBILITY_AUTO
            }.start()
        }
        layer.addView(pill("Skip intro",mint,forest,44) { finish() },FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM or Gravity.END).apply {
            setMargins(dp(24),0,dp(24),dp(44))
        })
        base.addView(layer,FrameLayout.LayoutParams(-1,-1))
        center.animate().setStartDelay(140).scaleX(.48f).scaleY(.36f).setDuration(230).withEndAction {
            if(!finished) center.animate().setStartDelay(0).scaleX(1.28f).scaleY(1.28f).setDuration(290).withEndAction {
                if(!finished) center.animate().scaleX(.06f).scaleY(.06f).alpha(.12f).setDuration(280).withEndAction { finish() }.start()
            }.start()
        }.start()
    }

    private fun history(): List<String> = runCatching {
        val data = JSONArray(prefs.getString("history", "[]") ?: "[]")
        List(data.length()) { data.getString(it) }
    }.getOrDefault(emptyList())

    private fun copy(value: String) {
        if (value.isNotBlank()) {
            val clipboard = getSystemService(ClipboardManager::class.java) ?: return
            clipboard.setPrimaryClip(ClipData.newPlainText("UtterDraft transcript", value))
            message = "Copied."
            refresh()
        }
    }

    private fun refresh() {
        if (!::action.isInitialized || page != Page.Dictation) return
        action.text = if (recognizer == null) "Start dictation" else "Stop dictation"
        action.isEnabled = !waiting
        status.text = message
    }

    private val speechLanguages = listOf("Phone language" to "", "English (India)" to "en-IN",
        "English (US)" to "en-US", "বাংলা (India)" to "bn-IN", "Hindi (India)" to "hi-IN")

    private fun currentSpeechLanguage() = speechLanguages.firstOrNull {
        it.second == prefs.getString("speech_language", "")
    } ?: speechLanguages.first()

    private fun chooseSpeechLanguage() {
        if (recognizer != null) return
        android.app.AlertDialog.Builder(this).setTitle("Offline dictation language")
            .setSingleChoiceItems(speechLanguages.map { it.first }.toTypedArray(),
                speechLanguages.indexOf(currentSpeechLanguage())) { dialog, selected ->
                prefs.edit().putString("speech_language", speechLanguages[selected].second).apply()
                message = "Language selected. Tap Start dictation to try it."
                dialog.dismiss()
                show()
            }.setNegativeButton("Cancel", null).show()
    }

    private fun recognitionIntent() = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
        putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
        currentSpeechLanguage().second.takeIf { it.isNotBlank() }?.let {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, it)
        }
    }

    private fun downloadSpeechLanguage() {
        if (recognizer != null) return
        if (android.os.Build.VERSION.SDK_INT < 33) {
            message = "Install the language in your phone’s offline speech settings, or choose an installed language here."
        } else if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            message = "This phone doesn’t have an available on-device speech service."
        } else {
            message = try {
                val downloader = modelDownloader ?: SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
                    .also { modelDownloader = it }
                downloader.triggerModelDownload(recognitionIntent())
                "Offline pack requested. If Android asks, approve the download, then try again."
            } catch (_: RuntimeException) {
                "Couldn’t request this pack. Choose another language or check your phone’s offline speech settings."
            }
        }
        refresh()
    }

    override fun onDestroy() {
        modelDownloader?.destroy()
        modelDownloader = null
        super.onDestroy()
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
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED ->
                            "${currentSpeechLanguage().first} isn’t supported offline by this phone. Choose another language."
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                            "${currentSpeechLanguage().first} isn’t installed for offline dictation. Download the pack or choose another language."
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
            val intent = recognitionIntent()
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
