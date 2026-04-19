package com.example.key_manager

import android.content.ClipboardManager
import android.content.Context
import android.inputmethodservice.InputMethodService
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

class E2EKeyboardService : InputMethodService() {
    private var methodChannel: MethodChannel? = null
    private var inputView: View? = null
    
    // Input mode components
    private var composeText: android.widget.TextView? = null
    private var composeArea: View? = null
    private var e2eToggle: android.widget.CompoundButton? = null
    private val textBuffer = StringBuilder()
    private var isShiftOn = false
    private var isE2EMode = true
    private var pendingEncryptText: String? = null
    private var vibrator: android.os.Vibrator? = null
    private var lastSpaceTime = 0L
    private var shouldAutoCapitalize = true
    // Inline contact picker (no Dialog — avoids Android 15 window type restrictions)
    private var contactPickerPanel: View? = null
    private var contactListView: ListView? = null
    private var pendingInsertKey = false
    
    override fun onCreate() {
        super.onCreate()
        
        // Get or create the shared Flutter engine
        val flutterEngine = MainActivity.getOrCreateSharedEngine(this)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.key_manager/keyboard")
        
        // Get vibrator for haptic feedback
        vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? android.os.Vibrator
        
        android.util.Log.d("E2EKeyboard", "Keyboard service created, engine: ${flutterEngine}, channel: ${methodChannel}")
    }
    
    override fun onCreateInputView(): View? {
        // Create unified keyboard view
        inputView = layoutInflater.inflate(R.layout.keyboard_input_layout, null)
        setupInputMode(inputView!!)
        
        return inputView
    }
    
    private fun setupInputMode(view: View) {
        composeText = view.findViewById(R.id.compose_text)
        composeArea = view.findViewById(R.id.compose_area)
        e2eToggle = view.findViewById(R.id.e2e_toggle)

        // Inline contact picker panel setup
        contactPickerPanel = view.findViewById(R.id.contact_picker_panel)
        contactListView = view.findViewById(R.id.contact_list_view)
        view.findViewById<Button>(R.id.btn_cancel_contact)?.setOnClickListener {
            hideContactPicker()
            pendingEncryptText = null
        }
        
        // Setup E2E toggle - now works bidirectionally
        e2eToggle?.setOnCheckedChangeListener { _, isChecked ->
            isE2EMode = isChecked
            composeArea?.visibility = if (isChecked) View.VISIBLE else View.GONE
            if (!isChecked) {
                clearBuffer()
            }
        }
        
        // Setup quick action buttons (top bar)
        view.findViewById<Button>(R.id.btn_encrypt_clipboard)?.setOnClickListener {
            performHapticFeedback()
            handleEncryptClipboardQuick()
        }
        
        view.findViewById<Button>(R.id.btn_decrypt_clipboard)?.setOnClickListener {
            performHapticFeedback()
            handleDecryptClipboardQuick()
        }
        
        view.findViewById<Button>(R.id.btn_attach_file)?.setOnClickListener {
            performHapticFeedback()
            handleAttachFile()
        }
        
        // Setup letter keys
        val letters = "qwertyuiopasdfghjklzxcvbnm"
        letters.forEach { char ->
            val keyId = resources.getIdentifier("key_$char", "id", packageName)
            view.findViewById<Button>(keyId)?.setOnClickListener {
                performHapticFeedback()
                handleKeyPress(char.toString())
            }
        }
        
        // Setup number keys
        (0..9).forEach { num ->
            val keyId = resources.getIdentifier("key_num_$num", "id", packageName)
            view.findViewById<Button>(keyId)?.setOnClickListener {
                performHapticFeedback()
                handleKeyPress(num.toString())
            }
        }
        
        // Setup space key with long-press for keyboard picker
        val spaceButton = view.findViewById<Button>(R.id.key_space)
        spaceButton?.setOnClickListener {
            performHapticFeedback()
            handleSpace()
        }
        spaceButton?.setOnLongClickListener {
            performHapticFeedback()
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
            imm.showInputMethodPicker()
            true
        }
        
        view.findViewById<Button>(R.id.key_comma)?.setOnClickListener {
            performHapticFeedback()
            handleKeyPress(",")
        }
        
        view.findViewById<Button>(R.id.key_period)?.setOnClickListener {
            performHapticFeedback()
            handleKeyPress(".")
        }
        
        view.findViewById<Button>(R.id.key_enter)?.setOnClickListener {
            performHapticFeedback()
            handleEnter()
        }
        
        view.findViewById<Button>(R.id.key_backspace)?.setOnClickListener {
            performHapticFeedback()
            handleBackspace()
        }
        
        view.findViewById<Button>(R.id.key_shift)?.setOnClickListener {
            performHapticFeedback()
            toggleShift()
        }
        
        view.findViewById<Button>(R.id.btn_send_encrypted)?.setOnClickListener {
            performHapticFeedback()
            handleSendEncrypted()
        }
        
        view.findViewById<Button>(R.id.btn_clear)?.setOnClickListener {
            performHapticFeedback()
            clearBuffer()
        }
    }
    
    private fun handleKeyPress(char: String) {
        var text = char
        
        // Apply shift or auto-capitalization
        if (char.length == 1 && char.matches(Regex("[a-z]"))) {
            if (isShiftOn || (shouldAutoCapitalize && !isE2EMode)) {
                text = char.uppercase()
                if (isShiftOn) {
                    isShiftOn = false
                    updateShiftKey()
                }
                shouldAutoCapitalize = false
            }
        }
        
        if (isE2EMode) {
            // E2E mode: add to buffer for encryption
            textBuffer.append(text)
            updateComposeDisplay()
        } else {
            // Normal mode: type directly into app
            currentInputConnection?.commitText(text, 1)
        }
    }
    
    private fun handleSpace() {
        val currentTime = System.currentTimeMillis()
        
        if (isE2EMode) {
            // E2E mode: add to buffer
            textBuffer.append(" ")
            updateComposeDisplay()
        } else {
            // Normal mode: check for double-space period
            if (currentTime - lastSpaceTime < 500) {
                // Double space within 500ms - convert to period + space
                currentInputConnection?.deleteSurroundingText(1, 0)
                currentInputConnection?.commitText(". ", 1)
                shouldAutoCapitalize = true
            } else {
                currentInputConnection?.commitText(" ", 1)
            }
        }
        
        lastSpaceTime = currentTime
    }
    
    private fun handleEnter() {
        if (isE2EMode) {
            textBuffer.append("\n")
            updateComposeDisplay()
        } else {
            currentInputConnection?.commitText("\n", 1)
            shouldAutoCapitalize = true
        }
    }
    
    private fun handleBackspace() {
        if (isE2EMode) {
            if (textBuffer.isNotEmpty()) {
                textBuffer.deleteCharAt(textBuffer.length - 1)
                updateComposeDisplay()
            }
        } else {
            currentInputConnection?.deleteSurroundingText(1, 0)
        }
    }
    
    private fun performHapticFeedback() {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            vibrator?.vibrate(android.os.VibrationEffect.createOneShot(10, android.os.VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION")
            vibrator?.vibrate(10)
        }
    }
    
    private fun toggleShift() {
        isShiftOn = !isShiftOn
        updateShiftKey()
    }
    
    private fun updateShiftKey() {
        inputView?.findViewById<Button>(R.id.key_shift)?.apply {
            backgroundTintList = if (isShiftOn) {
                android.content.res.ColorStateList.valueOf(0xFF4CAF50.toInt())
            } else {
                android.content.res.ColorStateList.valueOf(0xFF4A4A4C.toInt())
            }
        }
    }
    
    private fun clearBuffer() {
        textBuffer.clear()
        updateComposeDisplay()
    }
    
    private fun updateComposeDisplay() {
        composeText?.text = textBuffer.toString()
    }
    
    private fun handleEncryptClipboardQuick() {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clipData = clipboard.primaryClip
        
        if (clipData != null && clipData.itemCount > 0) {
            val text = clipData.getItemAt(0).text?.toString()
            if (text.isNullOrEmpty()) {
                android.widget.Toast.makeText(this, "Clipboard is empty", android.widget.Toast.LENGTH_SHORT).show()
                return
            }
            
            // Get contacts and show picker
            methodChannel?.invokeMethod("listContacts", null, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    val contacts = result as? List<Map<String, Any>>
                    if (contacts.isNullOrEmpty()) {
                        android.widget.Toast.makeText(this@E2EKeyboardService, "No contacts", android.widget.Toast.LENGTH_SHORT).show()
                        return
                    }
                    pendingEncryptText = text
                    showContactPicker(contacts)
                }
                
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    android.widget.Toast.makeText(this@E2EKeyboardService, "Error: $errorMessage", android.widget.Toast.LENGTH_SHORT).show()
                }
                
                override fun notImplemented() {}
            })
        } else {
            android.widget.Toast.makeText(this, "Clipboard is empty", android.widget.Toast.LENGTH_SHORT).show()
        }
    }
    
    private fun handleDecryptClipboardQuick() {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clipData = clipboard.primaryClip
        
        if (clipData != null && clipData.itemCount > 0) {
            val envelope = clipData.getItemAt(0).text?.toString()
            if (envelope.isNullOrEmpty()) {
                android.widget.Toast.makeText(this, "Clipboard is empty", android.widget.Toast.LENGTH_SHORT).show()
                return
            }
            
            methodChannel?.invokeMethod("decrypt", mapOf("envelope" to envelope), object : MethodChannel.Result {
                override fun success(result: Any?) {
                    val plaintext = result as? String
                    if (plaintext != null) {
                        currentInputConnection?.commitText(plaintext, 1)
                        android.widget.Toast.makeText(this@E2EKeyboardService, "✓ Decrypted", android.widget.Toast.LENGTH_SHORT).show()
                    }
                }
                
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    android.widget.Toast.makeText(this@E2EKeyboardService, "Error: $errorMessage", android.widget.Toast.LENGTH_SHORT).show()
                }
                
                override fun notImplemented() {}
            })
        } else {
            android.widget.Toast.makeText(this, "Clipboard is empty", android.widget.Toast.LENGTH_SHORT).show()
        }
    }
    
    private fun handleSendEncrypted() {
        val text = textBuffer.toString()
        if (text.isEmpty()) {
            android.widget.Toast.makeText(this, "No text to encrypt", android.widget.Toast.LENGTH_SHORT).show()
            return
        }
        
        // Get contacts and show picker
        methodChannel?.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val contacts = result as? List<Map<String, Any>>
                if (contacts.isNullOrEmpty()) {
                    android.widget.Toast.makeText(this@E2EKeyboardService, "No contacts. Add one in app first.", android.widget.Toast.LENGTH_SHORT).show()
                    return
                }
                
                pendingEncryptText = text
                showContactPicker(contacts)
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                android.widget.Toast.makeText(this@E2EKeyboardService, "Error: $errorMessage", android.widget.Toast.LENGTH_SHORT).show()
            }
            
            override fun notImplemented() {
                android.widget.Toast.makeText(this@E2EKeyboardService, "Method not available", android.widget.Toast.LENGTH_SHORT).show()
            }
        })
    }
    
    private fun encryptText(plaintext: String, recipientKey: String, recipientName: String) {
        val args = mapOf("plaintext" to plaintext, "recipientKey" to recipientKey)
        
        methodChannel?.invokeMethod("encrypt", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<String, Any>
                if (map?.get("success") == true) {
                    val encrypted = map["encrypted"] as? String
                    currentInputConnection?.commitText(encrypted, 1)
                    android.widget.Toast.makeText(this@E2EKeyboardService, "✓ Encrypted for $recipientName", android.widget.Toast.LENGTH_SHORT).show()
                    
                    // Clear buffer after successful encryption
                    clearBuffer()
                } else {
                    val error = map?.get("error") as? String ?: "Unknown error"
                    android.widget.Toast.makeText(this@E2EKeyboardService, "Failed: $error", android.widget.Toast.LENGTH_SHORT).show()
                }
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                android.widget.Toast.makeText(this@E2EKeyboardService, "Error: $errorMessage", android.widget.Toast.LENGTH_SHORT).show()
            }
            
            override fun notImplemented() {
                android.widget.Toast.makeText(this@E2EKeyboardService, "Method not available", android.widget.Toast.LENGTH_SHORT).show()
            }
        })
    }
    
    /**
     * Shows the inline contact picker panel — embedded directly in the keyboard view.
     * No Dialog or WindowManager calls: avoids BadTokenException on Android 13+/15.
     */
    private fun showContactPicker(contacts: List<Map<String, Any>>, insertKey: Boolean = false) {
        val panel = contactPickerPanel ?: return
        val listView = contactListView ?: return

        pendingInsertKey = insertKey
        val names = contacts.map { it["name"] as? String ?: "Unknown" }

        val adapter = ArrayAdapter(this, android.R.layout.simple_list_item_1, names)
        adapter.setNotifyOnChange(false)
        // Style each item for dark background
        listView.adapter = object : ArrayAdapter<String>(this, android.R.layout.simple_list_item_1, names) {
            override fun getView(position: Int, convertView: View?, parent: android.view.ViewGroup): View {
                val v = super.getView(position, convertView, parent)
                (v as? android.widget.TextView)?.apply {
                    setTextColor(0xFFFFFFFF.toInt())
                    setBackgroundColor(0x00000000)
                    textSize = 15f
                    setPadding(40, 20, 40, 20)
                }
                return v
            }
        }

        listView.setOnItemClickListener { _, _, which, _ ->
            val selectedContact = contacts[which]
            hideContactPicker()
            if (insertKey) {
                val publicKey = selectedContact["publicKey"] as? String
                if (publicKey != null) {
                    currentInputConnection?.commitText(publicKey, 1)
                    android.widget.Toast.makeText(this, "✓ Inserted key for ${names[which]}", android.widget.Toast.LENGTH_SHORT).show()
                }
            } else {
                val recipientKey = selectedContact["publicKey"] as? String
                if (recipientKey != null && pendingEncryptText != null) {
                    encryptText(pendingEncryptText!!, recipientKey, names[which])
                    pendingEncryptText = null
                }
            }
        }

        panel.visibility = View.VISIBLE
    }

    private fun hideContactPicker() {
        contactPickerPanel?.visibility = View.GONE
    }
    
    private fun handleAttachFile() {
        // Launch helper activity to handle contact selection and file picking
        try {
            val intent = android.content.Intent(this, FilePickerHelperActivity::class.java).apply {
                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            android.util.Log.e("E2EKeyboard", "Error launching file picker", e)
            android.widget.Toast.makeText(this, "Error: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
        }
    }
}

