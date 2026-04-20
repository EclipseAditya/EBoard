package com.example.key_manager

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.util.Base64
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.content.FileProvider
import androidx.core.view.inputmethod.InputConnectionCompat
import androidx.core.view.inputmethod.InputContentInfoCompat
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class E2EKeyboardService : InputMethodService() {
    companion object {
        private const val TAG = "E2EKeyboard"
        private const val ATTACH_PREFS = "ime_attach_state"
        private const val KEY_ATTACH_RECIPIENT = "attach_recipient"
        private const val KEY_ATTACH_RECIPIENT_KEY = "attach_recipient_key"
        private const val KEY_ATTACH_STATUS = "attach_status"
        private const val KEY_ATTACH_URI = "attach_uri"
        private const val KEY_ATTACH_ERROR = "attach_error"
    }

    private enum class EncryptTarget {
        INPUT_FIELD,
        CLIPBOARD_WINDOW,
    }

    private enum class ContactPickerAction {
        ENCRYPT,
        ATTACH_FILE,
    }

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
    private var pendingEncryptTarget: EncryptTarget = EncryptTarget.INPUT_FIELD
    private var pendingContactPickerAction: ContactPickerAction = ContactPickerAction.ENCRYPT
    private var attachRecipientKey: String? = null
    private var attachRecipientName: String? = null
    private var vibrator: android.os.Vibrator? = null
    private var lastSpaceTime = 0L
    private var shouldAutoCapitalize = true

    // Inline contact picker (no Dialog — avoids Android 15 window type restrictions)
    private var contactPickerPanel: View? = null
    private var contactListView: ListView? = null

    // Clipboard feature display window (read-only output + copy action)
    private var clipboardPanel: View? = null
    private var clipboardStatusText: TextView? = null
    private var clipboardResultText: TextView? = null
    private var clipboardCopyButton: Button? = null

    // Attach-file progress panel
    private var attachPanel: View? = null
    private var attachStatusText: TextView? = null
    private var attachDetailText: TextView? = null
    private var attachProgressBar: ProgressBar? = null

    private val filePickReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action != FilePickerHelperActivity.ACTION_FILE_PICK_RESULT) return

            val status = intent.getStringExtra(FilePickerHelperActivity.EXTRA_STATUS)
            when (status) {
                FilePickerHelperActivity.STATUS_OK -> {
                    val uriString = intent.getStringExtra(FilePickerHelperActivity.EXTRA_URI)
                    persistAttachResult(FilePickerHelperActivity.STATUS_OK, uriString, null)
                    if (uriString.isNullOrBlank()) {
                        showAttachError("Selected file is invalid")
                        return
                    }
                    val uri = runCatching { android.net.Uri.parse(uriString) }.getOrNull()
                    if (uri == null) {
                        showAttachError("Selected file URI is invalid")
                        return
                    }
                    processAttachUri(uri)
                }
                FilePickerHelperActivity.STATUS_CANCELLED -> {
                    persistAttachResult(FilePickerHelperActivity.STATUS_CANCELLED, null, null)
                    showAttachStatus("Attach cancelled", "")
                }
                else -> {
                    val error = intent?.getStringExtra(FilePickerHelperActivity.EXTRA_ERROR)
                    persistAttachResult(FilePickerHelperActivity.STATUS_ERROR, null, error)
                    showAttachError(error ?: "File picker failed")
                }
            }
        }
    }
    
    override fun onCreate() {
        super.onCreate()
        
        // Get or create the shared Flutter engine
        val flutterEngine = MainActivity.getOrCreateSharedEngine(this)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.key_manager/keyboard")
        
        // Get vibrator for haptic feedback
        vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? android.os.Vibrator

        val filter = IntentFilter(FilePickerHelperActivity.ACTION_FILE_PICK_RESULT)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(filePickReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(filePickReceiver, filter)
        }
        
        android.util.Log.d(TAG, "Keyboard service created, engine: ${flutterEngine}, channel: ${methodChannel}")
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(filePickReceiver) }
        super.onDestroy()
    }
    
    override fun onCreateInputView(): View? {
        // Create unified keyboard view
        inputView = layoutInflater.inflate(R.layout.keyboard_input_layout, null)
        setupInputMode(inputView!!)
        consumePendingAttachResultIfAny()
        
        return inputView
    }

    override fun onStartInputView(info: android.view.inputmethod.EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        consumePendingAttachResultIfAny()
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
            pendingEncryptTarget = EncryptTarget.INPUT_FIELD
            pendingContactPickerAction = ContactPickerAction.ENCRYPT
        }

        // Clipboard result window setup
        clipboardPanel = view.findViewById(R.id.clipboard_result_panel)
        clipboardStatusText = view.findViewById(R.id.clipboard_status_text)
        clipboardResultText = view.findViewById(R.id.clipboard_result_text)
        clipboardCopyButton = view.findViewById(R.id.btn_copy_clipboard_result)

        clipboardCopyButton?.setOnClickListener {
            val text = clipboardResultText?.text?.toString().orEmpty()
            if (text.isBlank()) {
                showToast("Nothing to copy")
                return@setOnClickListener
            }
            copyToClipboard(text, "e2e_result")
            showToast("Copied")
        }

        view.findViewById<Button>(R.id.btn_close_clipboard_result)?.setOnClickListener {
            hideClipboardPanel()
        }

        attachPanel = view.findViewById(R.id.attach_result_panel)
        attachStatusText = view.findViewById(R.id.attach_status_text)
        attachDetailText = view.findViewById(R.id.attach_detail_text)
        attachProgressBar = view.findViewById(R.id.attach_progress_bar)
        view.findViewById<Button>(R.id.btn_close_attach_result)?.setOnClickListener {
            hideAttachPanel()
        }
        
        // Setup E2E toggle - now works bidirectionally
        e2eToggle?.setOnCheckedChangeListener { _, isChecked ->
            isE2EMode = isChecked
            composeArea?.visibility = if (isChecked) View.VISIBLE else View.GONE
            if (!isChecked) {
                clearBuffer()
            }
        }

        view.findViewById<Button>(R.id.btn_encrypt_clipboard)?.setOnClickListener {
            performHapticFeedback()
            handleEncryptClipboard()
        }

        view.findViewById<Button>(R.id.btn_decrypt_clipboard)?.setOnClickListener {
            performHapticFeedback()
            handleDecryptClipboard()
        }
        
        view.findViewById<Button>(R.id.btn_attach_file)?.setOnClickListener {
            performHapticFeedback()
            handleAttachFileFromIme()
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
    
    private fun handleSendEncrypted() {
        val text = textBuffer.toString()
        if (text.isBlank()) {
            showToast("No text to encrypt")
            return
        }

        pendingEncryptText = text
        pendingEncryptTarget = EncryptTarget.INPUT_FIELD
        pendingContactPickerAction = ContactPickerAction.ENCRYPT
        requestContactsForEncryption()
    }

    private fun handleEncryptClipboard() {
        val text = readClipboardText()
        if (text == null) {
            showClipboardError("Clipboard is empty")
            return
        }

        if (text.length > 200000) {
            showClipboardError("Clipboard text is too large to encrypt")
            return
        }

        pendingEncryptText = text
        pendingEncryptTarget = EncryptTarget.CLIPBOARD_WINDOW
        pendingContactPickerAction = ContactPickerAction.ENCRYPT
        requestContactsForEncryption()
    }

    private fun requestContactsForEncryption() {
        if (pendingEncryptText.isNullOrBlank()) {
            showPendingTargetError("No text available to encrypt")
            return
        }

        val channel = methodChannel
        if (channel == null) {
            showPendingTargetError("Keyboard channel is not ready")
            return
        }

        channel.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                @Suppress("UNCHECKED_CAST")
                val contacts = result as? List<Map<String, Any>>
                if (contacts.isNullOrEmpty()) {
                    showPendingTargetError("No contacts found. Add one in the app first.")
                    return
                }

                val hasValidKeys = contacts.any { (it["publicKey"] as? String).isNullOrBlank().not() }
                if (!hasValidKeys) {
                    showPendingTargetError("No valid recipient keys found")
                    return
                }

                showContactPicker(contacts)
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showPendingTargetError(errorMessage ?: "Unable to load contacts")
            }

            override fun notImplemented() {
                showPendingTargetError("Contact listing is not available")
            }
        })
    }

    private fun encryptText(
        plaintext: String,
        recipientKey: String,
        recipientName: String,
        target: EncryptTarget,
    ) {
        val channel = methodChannel
        if (channel == null) {
            showEncryptResultError(target, "Keyboard channel is not ready")
            return
        }

        val args = mapOf("plaintext" to plaintext, "recipientKey" to recipientKey)

        channel.invokeMethod("encrypt", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<*, *>
                if (map == null) {
                    showEncryptResultError(target, "Invalid encrypt response")
                    return
                }

                val success = map["success"] == true
                if (!success) {
                    val error = map["error"] as? String ?: "Encryption failed"
                    showEncryptResultError(target, friendlyEncryptError(error))
                    return
                }

                val encrypted = map["encrypted"] as? String
                if (encrypted.isNullOrBlank()) {
                    showEncryptResultError(target, "Encrypted text is empty")
                    return
                }

                when (target) {
                    EncryptTarget.INPUT_FIELD -> {
                        currentInputConnection?.commitText(encrypted, 1)
                        clearBuffer()
                        showToast("Encrypted for $recipientName")
                    }
                    EncryptTarget.CLIPBOARD_WINDOW -> {
                        copyToClipboard(encrypted, "encrypted_text")
                        showClipboardResult(
                            status = "Encrypted for $recipientName and copied to clipboard",
                            text = encrypted,
                            isError = false,
                        )
                    }
                }
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showEncryptResultError(target, errorMessage ?: "Encryption channel error")
            }

            override fun notImplemented() {
                showEncryptResultError(target, "Encryption is not available")
            }
        })
    }

    private fun handleDecryptClipboard() {
        val encrypted = readClipboardText()
        if (encrypted == null) {
            showClipboardError("Clipboard is empty")
            return
        }

        if (!looksLikeEnvelope(encrypted)) {
            showClipboardError("Clipboard does not contain a valid encrypted envelope")
            return
        }

        val channel = methodChannel
        if (channel == null) {
            showClipboardError("Keyboard channel is not ready")
            return
        }

        channel.invokeMethod("decrypt", mapOf("encrypted" to encrypted), object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<*, *>
                if (map == null) {
                    showClipboardError("Invalid decrypt response")
                    return
                }

                val success = map["success"] == true
                if (!success) {
                    val err = map["error"] as? String ?: "Decryption failed"
                    showClipboardError(friendlyDecryptError(err))
                    return
                }

                val plaintext = map["plaintext"] as? String
                if (plaintext.isNullOrEmpty()) {
                    showClipboardError("Decryption returned empty plaintext")
                    return
                }

                showClipboardResult(
                    status = "Decryption successful",
                    text = plaintext,
                    isError = false,
                )
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showClipboardError(errorMessage ?: "Decryption channel error")
            }

            override fun notImplemented() {
                showClipboardError("Decryption is not available")
            }
        })
    }
    
    /**
     * Shows the inline contact picker panel — embedded directly in the keyboard view.
     * No Dialog or WindowManager calls: avoids BadTokenException on Android 13+/15.
     */
    private fun showContactPicker(contacts: List<Map<String, Any>>) {
        val panel = contactPickerPanel ?: return
        val listView = contactListView ?: return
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

            val recipientKey = selectedContact["publicKey"] as? String
            val recipientName = names[which]

            if (pendingContactPickerAction == ContactPickerAction.ATTACH_FILE) {
                if (recipientKey.isNullOrBlank()) {
                    showAttachError("Selected contact has no valid public key")
                    return@setOnItemClickListener
                }
                attachRecipientKey = recipientKey
                attachRecipientName = recipientName
                persistAttachRecipient(recipientName, recipientKey)
                launchAttachFilePicker()
                return@setOnItemClickListener
            }

            val pendingText = pendingEncryptText
            val target = pendingEncryptTarget
            pendingEncryptText = null

            if (recipientKey.isNullOrBlank()) {
                showEncryptResultError(target, "Selected contact has no valid public key")
                return@setOnItemClickListener
            }

            if (pendingText.isNullOrBlank()) {
                showEncryptResultError(target, "No text available to encrypt")
                return@setOnItemClickListener
            }

            encryptText(pendingText, recipientKey, names[which], target)
        }

        hideAttachPanel()
        hideClipboardPanel()
        panel.visibility = View.VISIBLE
    }

    private fun hideContactPicker() {
        contactPickerPanel?.visibility = View.GONE
    }

    private fun showClipboardResult(status: String, text: String, isError: Boolean) {
        hideContactPicker()
        clipboardPanel?.visibility = View.VISIBLE
        clipboardStatusText?.text = status
        clipboardStatusText?.setTextColor(
            if (isError) 0xFFFFB4AB.toInt() else 0xFFA5D6A7.toInt(),
        )
        clipboardResultText?.text = text
        clipboardCopyButton?.isEnabled = text.isNotBlank()
        clipboardCopyButton?.alpha = if (text.isNotBlank()) 1f else 0.5f
    }

    private fun showClipboardError(message: String) {
        showClipboardResult(
            status = message,
            text = "",
            isError = true,
        )
    }

    private fun hideClipboardPanel() {
        clipboardPanel?.visibility = View.GONE
        clipboardStatusText?.text = ""
        clipboardResultText?.text = ""
        clipboardCopyButton?.isEnabled = false
        clipboardCopyButton?.alpha = 0.5f
    }

    private fun showAttachStatus(status: String, detail: String, inProgress: Boolean = false, isError: Boolean = false) {
        hideContactPicker()
        hideClipboardPanel()
        attachPanel?.visibility = View.VISIBLE
        attachStatusText?.text = status
        attachStatusText?.setTextColor(if (isError) 0xFFFFB4AB.toInt() else 0xFFA5D6A7.toInt())
        attachDetailText?.text = detail
        attachProgressBar?.visibility = if (inProgress) View.VISIBLE else View.GONE
    }

    private fun showAttachError(message: String) {
        showAttachStatus(status = message, detail = "", inProgress = false, isError = true)
    }

    private fun hideAttachPanel() {
        attachPanel?.visibility = View.GONE
        attachStatusText?.text = ""
        attachDetailText?.text = ""
        attachProgressBar?.visibility = View.GONE
    }

    private fun handleAttachFileFromIme() {
        hideAttachPanel()
        hideContactPicker()
        hideClipboardPanel()

        try {
            MainActivity.setPendingOpenEncryptFile(this, autoPickFile = true, autoEncrypt = false)
            val intent = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            startActivity(intent)
            showToast("Opening Encrypt File")
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Error launching Encrypt File flow", e)
            showToast("Unable to open Encrypt File")
        }
    }

    private fun launchAttachFilePicker() {
        try {
            val intent = Intent(this, FilePickerHelperActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            showAttachStatus(
                status = "Select file from Files app",
                detail = "Recipient: ${attachRecipientName ?: "Unknown"}",
                inProgress = true,
                isError = false,
            )
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Error launching file picker", e)
            showAttachError("Error opening file picker")
        }
    }

    private fun processAttachUri(fileUri: android.net.Uri) {
        restoreAttachRecipientFromPrefs()
        val key = attachRecipientKey
        val name = attachRecipientName ?: "Recipient"
        if (key.isNullOrBlank()) {
            showAttachError("Recipient key missing")
            return
        }

        val displayName = resolveDisplayName(fileUri)
        val fileSize = resolveFileSize(fileUri)
        if (fileSize != null && fileSize <= 0L) {
            showAttachError("Selected file is empty")
            return
        }
        if (fileSize != null && fileSize > 50L * 1024L * 1024L) {
            showAttachError("Selected file is too large (max 50 MB)")
            return
        }

        val workingFile = copyUriToWorkingFile(fileUri, displayName)
        if (workingFile == null) {
            showAttachError("Cannot access selected file")
            return
        }

        val channel = methodChannel
        if (channel == null) {
            showAttachError("Keyboard channel is not ready")
            return
        }

        showAttachStatus(
            status = "Encrypting file...",
            detail = "Recipient: $name",
            inProgress = true,
            isError = false,
        )

        val args = mapOf(
            "sourceFilePath" to workingFile.absolutePath,
            "recipientKey" to key,
        )

        channel.invokeMethod("encryptFile", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<*, *>
                if (map == null) {
                    showAttachError("Encryption failed: invalid response")
                    return
                }

                val success = map["success"] == true
                if (!success) {
                    val error = map["error"] as? String ?: "Unknown error"
                    showAttachError("Encryption failed: $error")
                    return
                }

                val encryptedPath = map["encryptedFilePath"] as? String
                if (encryptedPath.isNullOrBlank()) {
                    showAttachError("Encryption failed: no output file")
                    return
                }

                val attached = commitEncryptedFileToInput(encryptedPath)
                if (attached) {
                    showAttachStatus(
                        status = "Encrypted file attached",
                        detail = "Ready to send in current app",
                        inProgress = false,
                        isError = false,
                    )
                } else {
                    launchShareFallback(encryptedPath)
                    showAttachStatus(
                        status = "Direct attach not supported",
                        detail = "Opened share sheet as fallback",
                        inProgress = false,
                        isError = false,
                    )
                }

                runCatching { if (workingFile.exists()) workingFile.delete() }
                clearAttachStatePrefs()
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                showAttachError(errorMessage ?: "Encryption channel error")
                runCatching { if (workingFile.exists()) workingFile.delete() }
            }

            override fun notImplemented() {
                showAttachError("File encryption is not available")
                runCatching { if (workingFile.exists()) workingFile.delete() }
            }
        })
    }

    private fun commitEncryptedFileToInput(encryptedFilePath: String): Boolean {
        val file = File(encryptedFilePath)
        if (!file.exists()) return false

        val ic = currentInputConnection ?: return false
        val editorInfo = currentInputEditorInfo ?: return false

        val contentUri = runCatching {
            FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
        }.getOrNull() ?: return false

        val description = android.content.ClipDescription(
            "Encrypted file",
            arrayOf("application/e2e", "application/octet-stream"),
        )

        val contentInfo = InputContentInfoCompat(contentUri, description, null)

        return try {
            InputConnectionCompat.commitContent(
                ic,
                editorInfo,
                contentInfo,
                InputConnectionCompat.INPUT_CONTENT_GRANT_READ_URI_PERMISSION,
                null,
            )
        } catch (_: Exception) {
            false
        }
    }

    private fun launchShareFallback(encryptedFilePath: String) {
        try {
            val file = File(encryptedFilePath)
            if (!file.exists()) return
            val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, "Encrypted File")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = ClipData.newUri(contentResolver, "encrypted_file", uri)
            }
            val chooser = Intent.createChooser(shareIntent, "Share encrypted file").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(chooser)
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Share fallback failed", e)
        }
    }

    private fun resolveDisplayName(uri: android.net.Uri): String {
        val fallback = "attachment_${System.currentTimeMillis()}"
        return runCatching {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (idx >= 0 && cursor.moveToFirst()) {
                    val raw = cursor.getString(idx)
                    sanitizeFileName(raw)
                } else fallback
            } ?: fallback
        }.getOrElse { fallback }
    }

    private fun resolveFileSize(uri: android.net.Uri): Long? {
        return runCatching {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.SIZE)
                if (idx >= 0 && cursor.moveToFirst()) cursor.getLong(idx) else null
            }
        }.getOrNull()
    }

    private fun copyUriToWorkingFile(uri: android.net.Uri, displayName: String): File? {
        return try {
            val workDir = File(cacheDir, "ime_attach").apply { mkdirs() }
            val randomTag = UUID.randomUUID().toString().replace("-", "")
            val target = File(workDir, "${randomTag}_${displayName}")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(target).use { output ->
                    input.copyTo(output)
                    output.flush()
                }
            }
            if (!target.exists() || target.length() <= 0L) null else target
        } catch (e: Exception) {
            android.util.Log.e(TAG, "Failed to copy uri to working file", e)
            null
        }
    }

    private fun sanitizeFileName(rawName: String?): String {
        val fallback = "attachment_${System.currentTimeMillis()}"
        if (rawName.isNullOrBlank()) return fallback
        return rawName.replace(Regex("[^a-zA-Z0-9._-]"), "_").take(80).ifBlank { fallback }
    }

    private fun prefs(): android.content.SharedPreferences {
        return getSharedPreferences(ATTACH_PREFS, Context.MODE_PRIVATE)
    }

    private fun persistAttachRecipient(name: String, key: String) {
        prefs().edit()
            .putString(KEY_ATTACH_RECIPIENT, name)
            .putString(KEY_ATTACH_RECIPIENT_KEY, key)
            .apply()
    }

    private fun restoreAttachRecipientFromPrefs() {
        if (attachRecipientName.isNullOrBlank()) {
            attachRecipientName = prefs().getString(KEY_ATTACH_RECIPIENT, null)
        }
        if (attachRecipientKey.isNullOrBlank()) {
            attachRecipientKey = prefs().getString(KEY_ATTACH_RECIPIENT_KEY, null)
        }
    }

    private fun persistAttachResult(status: String, uri: String?, error: String?) {
        prefs().edit()
            .putString(KEY_ATTACH_STATUS, status)
            .putString(KEY_ATTACH_URI, uri)
            .putString(KEY_ATTACH_ERROR, error)
            .apply()
    }

    private fun consumePendingAttachResultIfAny() {
        restoreAttachRecipientFromPrefs()
        val p = prefs()
        val status = p.getString(KEY_ATTACH_STATUS, null) ?: return
        val uri = p.getString(KEY_ATTACH_URI, null)
        val err = p.getString(KEY_ATTACH_ERROR, null)

        p.edit()
            .remove(KEY_ATTACH_STATUS)
            .remove(KEY_ATTACH_URI)
            .remove(KEY_ATTACH_ERROR)
            .apply()

        when (status) {
            FilePickerHelperActivity.STATUS_OK -> {
                if (uri.isNullOrBlank()) {
                    showAttachError("Selected file is invalid")
                    return
                }
                val parsed = runCatching { android.net.Uri.parse(uri) }.getOrNull()
                if (parsed == null) {
                    showAttachError("Selected file URI is invalid")
                    return
                }
                processAttachUri(parsed)
            }
            FilePickerHelperActivity.STATUS_CANCELLED -> {
                showAttachStatus("Attach cancelled", "", inProgress = false, isError = false)
            }
            else -> {
                showAttachError(err ?: "File picker failed")
            }
        }
    }

    private fun clearAttachStatePrefs() {
        prefs().edit()
            .remove(KEY_ATTACH_RECIPIENT)
            .remove(KEY_ATTACH_RECIPIENT_KEY)
            .remove(KEY_ATTACH_STATUS)
            .remove(KEY_ATTACH_URI)
            .remove(KEY_ATTACH_ERROR)
            .apply()
    }

    private fun showPendingTargetError(message: String) {
        when (pendingEncryptTarget) {
            EncryptTarget.CLIPBOARD_WINDOW -> showClipboardError(message)
            EncryptTarget.INPUT_FIELD -> showToast(message)
        }
    }

    private fun showEncryptResultError(target: EncryptTarget, message: String) {
        when (target) {
            EncryptTarget.CLIPBOARD_WINDOW -> showClipboardError(message)
            EncryptTarget.INPUT_FIELD -> showToast(message)
        }
    }

    private fun readClipboardText(): String? {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return null
        val clip = clipboard.primaryClip ?: return null
        if (clip.itemCount == 0) return null
        val raw = clip.getItemAt(0).coerceToText(this)?.toString()?.trim()
        if (raw.isNullOrEmpty()) return null
        return raw
    }

    private fun copyToClipboard(text: String, label: String) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
        clipboard.setPrimaryClip(ClipData.newPlainText(label, text))
    }

    private fun looksLikeEnvelope(value: String): Boolean {
        if (value.length < 20) return false
        if (value.contains(' ') || value.contains('\n') || value.contains('\r')) return false

        val padded = padBase64(value)
        val decoded = try {
            Base64.decode(padded, Base64.URL_SAFE or Base64.NO_WRAP)
        } catch (_: Exception) {
            return false
        }

        val json = try {
            JSONObject(String(decoded, Charsets.UTF_8))
        } catch (_: Exception) {
            return false
        }

        return json.has("ver") &&
            json.has("alg") &&
            json.has("eph") &&
            json.has("nonce") &&
            json.has("ct") &&
            json.has("tag")
    }

    private fun padBase64(value: String): String {
        val rem = value.length % 4
        return if (rem == 0) value else value + "=".repeat(4 - rem)
    }

    private fun friendlyEncryptError(raw: String): String {
        return when {
            raw.contains("E-RECIPIENT-EMPTY") -> "Recipient key is missing"
            raw.contains("E-RECIPIENT-NOT-BASE64URL") -> "Recipient key format is invalid"
            raw.contains("E-RECIPIENT-LEN-") -> "Recipient key length is invalid"
            raw.contains("E-PLAINTEXT-EMPTY") -> "Nothing to encrypt"
            else -> raw
        }
    }

    private fun friendlyDecryptError(raw: String): String {
        return when {
            raw.contains("E-VER-UNSUPPORTED") -> "Unsupported encrypted version"
            raw.contains("E-ALG-UNSUPPORTED") -> "Unsupported encryption algorithm"
            raw.contains("E-ENVELOPE-EMPTY") -> "Encrypted payload is empty"
            raw.contains("Identity missing") -> "No local identity found for decryption"
            raw.contains("SecretBoxAuthenticationError") -> "Cannot decrypt with this profile"
            raw.contains("FormatException") -> "Encrypted envelope format is invalid"
            else -> raw
        }
    }

    private fun showToast(message: String) {
        android.widget.Toast.makeText(this, message, android.widget.Toast.LENGTH_SHORT).show()
    }
    
    // Attach flow is now handled by handleAttachFileFromIme() + file picker result broadcast.
}

