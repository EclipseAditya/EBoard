package com.example.key_manager

import android.app.AlertDialog
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

/**
 * Robust app-side flow for IME attach: select contact -> pick file -> encrypt -> share.
 */
class FilePickerHelperActivity : ComponentActivity() {
    private data class NativeContact(
        val name: String,
        val publicKey: String,
    )

    private var methodChannel: MethodChannel? = null
    private var selectedRecipient: NativeContact? = null
    private var contacts: List<NativeContact> = emptyList()
    private var progressDialog: AlertDialog? = null
    private var workingSourceFile: File? = null

    private val openDocumentLauncher =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
            if (uri == null) {
                finish()
                return@registerForActivityResult
            }
            handlePickedUri(uri)
        }

    companion object {
        const val TAG = "FilePickerHelper"
        const val ACTION_FILE_PICK_RESULT = "com.example.key_manager.action.FILE_PICK_RESULT"
        const val EXTRA_STATUS = "status"
        const val EXTRA_URI = "uri"
        const val EXTRA_ERROR = "error"
        const val STATUS_OK = "ok"
        const val STATUS_CANCELLED = "cancelled"
        const val STATUS_ERROR = "error"
        private const val MAX_FILE_BYTES = 50L * 1024L * 1024L
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val flutterEngine = FlutterEngineCache.getInstance().get(MainActivity.SHARED_ENGINE_ID)
            ?: MainActivity.getOrCreateSharedEngine(this)

        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.key_manager/keyboard",
        )

        loadContactsAndShowPicker()
    }

    override fun onDestroy() {
        progressDialog?.dismiss()
        progressDialog = null
        workingSourceFile?.let {
            runCatching {
                if (it.exists()) it.delete()
            }
        }
        super.onDestroy()
    }

    private fun loadContactsAndShowPicker() {
        val channel = methodChannel
        if (channel == null) {
            finish()
            return
        }

        channel.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                contacts = parseContacts(result)
                if (contacts.isEmpty()) {
                    showToast("No valid contacts. Add one in app first.")
                    finish()
                    return
                }
                showContactPicker()
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                Log.e(TAG, "Error loading contacts: $errorCode $errorMessage")
                showToast(errorMessage ?: "Unable to load contacts")
                finish()
            }

            override fun notImplemented() {
                showToast("Contact listing is unavailable")
                finish()
            }
        })
    }

    private fun parseContacts(result: Any?): List<NativeContact> {
        val raw = result as? List<*> ?: return emptyList()
        return raw.mapIndexedNotNull { index, item ->
            val map = item as? Map<*, *> ?: return@mapIndexedNotNull null

            val key = (
                (map["publicKey"] as? String)
                    ?: (map["public_key"] as? String)
                    ?: (map["key"] as? String)
            )?.trim().orEmpty()
            if (key.isBlank()) return@mapIndexedNotNull null

            val rawName = (
                (map["name"] as? String)
                    ?: (map["displayName"] as? String)
                    ?: (map["display_name"] as? String)
                    ?: (map["contactName"] as? String)
            )?.trim().orEmpty()

            val fallbackName = "Contact ${index + 1} (${key.take(8)}...)"
            val name = if (rawName.isBlank()) fallbackName else rawName

            NativeContact(name, key)
        }
    }

    private fun showContactPicker() {
        val names = contacts.map { it.name }.toTypedArray()
        AlertDialog.Builder(this)
            .setTitle("Encrypt and Share File")
            .setMessage("Select recipient")
            .setItems(names) { _, which ->
                val selected = contacts.getOrNull(which)
                if (selected == null) {
                    showToast("Invalid contact")
                    finish()
                    return@setItems
                }
                selectedRecipient = selected
                launchFilePicker()
            }
            .setNegativeButton("Cancel") { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun launchFilePicker() {
        try {
            openDocumentLauncher.launch(arrayOf("*/*"))
        } catch (e: Exception) {
            Log.e(TAG, "Error launching file picker", e)
            showToast("Error opening file picker")
            finish()
        }
    }

    private fun handlePickedUri(fileUri: Uri) {
        val recipient = selectedRecipient
        if (recipient == null) {
            showToast("Recipient missing")
            finish()
            return
        }

        val persistFlags = Intent.FLAG_GRANT_READ_URI_PERMISSION
        runCatching {
            contentResolver.takePersistableUriPermission(fileUri, persistFlags)
        }

        val size = resolveFileSize(fileUri)
        if (size != null && size <= 0L) {
            showToast("Selected file is empty")
            finish()
            return
        }
        if (size != null && size > MAX_FILE_BYTES) {
            showToast("Selected file is too large (max 50 MB)")
            finish()
            return
        }

        val displayName = resolveDisplayName(fileUri)
        val sourceFile = copyUriToWorkingFile(fileUri, displayName)
        if (sourceFile == null) {
            showToast("Cannot access selected file")
            finish()
            return
        }

        workingSourceFile = sourceFile
        encryptAndShareFile(sourceFile.absolutePath, recipient)
    }

    private fun encryptAndShareFile(sourceFilePath: String, recipient: NativeContact) {
        val channel = methodChannel
        if (channel == null) {
            showToast("Keyboard channel unavailable")
            finish()
            return
        }

        showProgress("Encrypting file for ${recipient.name}...")

        val args = mapOf(
            "sourceFilePath" to sourceFilePath,
            "recipientKey" to recipient.publicKey,
        )

        channel.invokeMethod("encryptFile", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                hideProgress()
                val map = result as? Map<*, *>
                if (map == null) {
                    showToast("Encryption failed: invalid response")
                    finish()
                    return
                }

                val success = map["success"] == true
                if (!success) {
                    val error = map["error"] as? String ?: "Unknown error"
                    showToast("Encryption failed: $error")
                    finish()
                    return
                }

                val encryptedFilePath = map["encryptedFilePath"] as? String
                if (encryptedFilePath.isNullOrBlank()) {
                    showToast("Encryption failed: no output file")
                    finish()
                    return
                }

                launchShareSheet(encryptedFilePath, recipient)
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                hideProgress()
                Log.e(TAG, "encryptFile error: $errorCode $errorMessage")
                showToast(errorMessage ?: "Encryption channel error")
                finish()
            }

            override fun notImplemented() {
                hideProgress()
                showToast("File encryption method unavailable")
                finish()
            }
        })
    }

    private fun launchShareSheet(encryptedFilePath: String, recipient: NativeContact) {
        try {
            val file = File(encryptedFilePath)
            if (!file.exists()) {
                showToast("Encrypted file missing")
                finish()
                return
            }

            val uri = FileProvider.getUriForFile(
                this,
                "${packageName}.fileprovider",
                file,
            )

            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, "Encrypted File")
                putExtra(Intent.EXTRA_TEXT, "Encrypted for ${recipient.name}")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = ClipData.newUri(contentResolver, "encrypted_file", uri)
            }

            val chooser = Intent.createChooser(shareIntent, "Share encrypted file")
            startActivity(chooser)
            showToast("Encrypted file ready to share")
            finish()
        } catch (e: Exception) {
            Log.e(TAG, "Error sharing file", e)
            showToast("Error opening share sheet")
            finish()
        }
    }

    private fun showProgress(message: String) {
        hideProgress()
        val progress = android.widget.ProgressBar(this).apply {
            isIndeterminate = true
        }
        progressDialog = AlertDialog.Builder(this)
            .setTitle("Encrypting")
            .setMessage(message)
            .setView(progress)
            .setCancelable(false)
            .show()
    }

    private fun hideProgress() {
        progressDialog?.dismiss()
        progressDialog = null
    }

    private fun resolveDisplayName(uri: Uri): String {
        val fallback = "attachment_${System.currentTimeMillis()}"
        return runCatching {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (idx >= 0 && cursor.moveToFirst()) {
                    sanitizeFileName(cursor.getString(idx))
                } else fallback
            } ?: fallback
        }.getOrElse { fallback }
    }

    private fun resolveFileSize(uri: Uri): Long? {
        return runCatching {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.SIZE)
                if (idx >= 0 && cursor.moveToFirst()) cursor.getLong(idx) else null
            }
        }.getOrNull()
    }

    private fun copyUriToWorkingFile(uri: Uri, displayName: String): File? {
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
            Log.e(TAG, "Failed to copy uri to working file", e)
            null
        }
    }

    private fun sanitizeFileName(rawName: String?): String {
        val fallback = "attachment_${System.currentTimeMillis()}"
        if (rawName.isNullOrBlank()) return fallback
        return rawName
            .trim()
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .take(80)
            .ifBlank { fallback }
    }

    private fun showToast(message: String) {
        android.widget.Toast.makeText(this, message, android.widget.Toast.LENGTH_SHORT).show()
    }
}
