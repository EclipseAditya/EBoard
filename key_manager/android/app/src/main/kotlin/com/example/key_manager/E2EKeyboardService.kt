package com.example.key_manager

import android.app.AlertDialog
import android.content.ClipboardManager
import android.content.Context
import android.inputmethodservice.InputMethodService
import android.view.View
import android.widget.Button
import android.widget.ArrayAdapter
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

class E2EKeyboardService : InputMethodService() {
    private var methodChannel: MethodChannel? = null
    private var simpleView: View? = null
    private var inputView: View? = null
    private var currentView: View? = null
    private var isInputMode = false
    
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
        // Create simple mode view
        simpleView = layoutInflater.inflate(R.layout.keyboard_layout, null)
        setupSimpleMode(simpleView!!)
        
        // Create input mode view
        inputView = layoutInflater.inflate(R.layout.keyboard_input_layout, null)
        setupInputMode(inputView!!)
        
        currentView = simpleView
        return currentView
    }
    
    private fun setupSimpleMode(view: View) {
        val statusText = view.findViewById<android.widget.TextView>(R.id.status_text)
        
        view.findViewById<Button>(R.id.btn_encrypt)?.setOnClickListener {
            handleEncryptClipboard(statusText)
        }
        
        view.findViewById<Button>(R.id.btn_decrypt)?.setOnClickListener {
            handleDecryptClipboard(statusText)
        }
        
        view.findViewById<Button>(R.id.btn_contacts)?.setOnClickListener {
            handleContactsInsert(statusText)
        }
        
        view.findViewById<Button>(R.id.btn_input_mode)?.setOnClickListener {
            switchToInputMode()
        }
        
        view.findViewById<Button>(R.id.btn_switch_keyboard)?.setOnClickListener {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
            imm.showInputMethodPicker()
        }
    }
    
    private fun setupInputMode(view: View) {
        composeText = view.findViewById(R.id.compose_text)
        composeArea = view.findViewById(R.id.compose_area)
        e2eToggle = view.findViewById(R.id.e2e_toggle)
        
        // Setup E2E toggle
        e2eToggle?.setOnCheckedChangeListener { _, isChecked ->
            isE2EMode = isChecked
            composeArea?.visibility = if (isChecked) View.VISIBLE else View.GONE
            if (!isChecked) {
                clearBuffer()
            }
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
        
        // Setup special keys
        view.findViewById<Button>(R.id.key_space)?.setOnClickListener {
            performHapticFeedback()
            handleSpace()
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
        
        view.findViewById<Button>(R.id.btn_simple_mode)?.setOnClickListener {
            switchToSimpleMode()
        }
        
        view.findViewById<Button>(R.id.btn_switch_keyboard)?.setOnClickListener {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager
            imm.showInputMethodPicker()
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
    
    private fun switchToSimpleMode() {
        isInputMode = false
        setInputView(simpleView)
        currentView = simpleView
    }
    
    private fun switchToInputMode() {
        isInputMode = true
        setInputView(inputView)
        currentView = inputView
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
    
    private fun handleEncryptClipboard(statusText: android.widget.TextView) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clipText = clipboard.primaryClip?.getItemAt(0)?.text?.toString()
        
        if (clipText.isNullOrEmpty()) {
            showStatus(statusText, "No text in clipboard")
            return
        }
        
        showStatus(statusText, "Loading contacts...")
        
        methodChannel?.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val contacts = result as? List<Map<String, Any>>
                if (contacts.isNullOrEmpty()) {
                    showStatus(statusText, "No contacts. Add one in app first.")
                    return
                }
                
                pendingEncryptText = clipText
                showContactPicker(contacts)
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showStatus(statusText, "Error: $errorMessage")
            }
            
            override fun notImplemented() {
                showStatus(statusText, "Method not available")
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
                    if (isInputMode) {
                        clearBuffer()
                    }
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
    
    private fun handleDecryptClipboard(statusText: android.widget.TextView) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clipText = clipboard.primaryClip?.getItemAt(0)?.text?.toString()
        
        if (clipText.isNullOrEmpty()) {
            showStatus(statusText, "No text in clipboard")
            return
        }
        
        showStatus(statusText, "Decrypting...")
        val args = mapOf("encrypted" to clipText)
        
        methodChannel?.invokeMethod("decrypt", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<String, Any>
                if (map?.get("success") == true) {
                    val plaintext = map["plaintext"] as? String
                    currentInputConnection?.commitText(plaintext, 1)
                    showStatus(statusText, "✓ Decrypted")
                } else {
                    val error = map?.get("error") as? String ?: "Unknown error"
                    showStatus(statusText, "Failed: $error")
                }
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showStatus(statusText, "Error: $errorMessage")
            }
            
            override fun notImplemented() {
                showStatus(statusText, "Method not available")
            }
        })
    }
    
    private fun handleContactsInsert(statusText: android.widget.TextView) {
        showStatus(statusText, "Loading contacts...")
        methodChannel?.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val contacts = result as? List<Map<String, Any>>
                if (contacts.isNullOrEmpty()) {
                    showStatus(statusText, "No contacts")
                    return
                }
                
                showContactPicker(contacts, insertKey = true)
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showStatus(statusText, "Error: $errorMessage")
            }
            
            override fun notImplemented() {
                showStatus(statusText, "Method not available")
            }
        })
    }
    
    private fun showContactPicker(contacts: List<Map<String, Any>>, insertKey: Boolean = false) {
        try {
            val names = contacts.map { it["name"] as? String ?: "Unknown" }.toTypedArray()
            
            val dialog = AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setTitle("Select Contact")
                .setItems(names) { _, which ->
                    val selectedContact = contacts[which]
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
                .setNegativeButton("Cancel") { _, _ ->
                    pendingEncryptText = null
                }
                .create()
            
            dialog.window?.setType(android.view.WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY)
            dialog.show()
        } catch (e: Exception) {
            android.util.Log.e("E2EKeyboard", "Error showing contact picker", e)
            android.widget.Toast.makeText(this, "Error: ${e.message}", android.widget.Toast.LENGTH_SHORT).show()
        }
    }
    
    private fun showStatus(textView: android.widget.TextView, message: String) {
        textView.apply {
            text = message
            visibility = android.view.View.VISIBLE
            postDelayed({
                visibility = android.view.View.GONE
            }, 3000)
        }
    }
}
