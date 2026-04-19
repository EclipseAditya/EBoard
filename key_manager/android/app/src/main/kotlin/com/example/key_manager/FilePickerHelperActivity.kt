package com.example.key_manager

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

/**
 * Transparent helper activity for file encryption from keyboard.
 * Flow: Select contact → Pick file → Encrypt → Share
 */
class FilePickerHelperActivity : Activity() {
    private var methodChannel: MethodChannel? = null
    private var selectedRecipientKey: String? = null
    private var selectedRecipientName: String? = null
    private var contacts: List<Map<String, Any>>? = null
    
    companion object {
        private const val FILE_PICKER_REQUEST = 1001
        const val TAG = "FilePickerHelper"
    }
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Get Flutter engine and method channel
        val flutterEngine = FlutterEngineCache.getInstance().get(MainActivity.SHARED_ENGINE_ID)
        if (flutterEngine == null) {
            Log.e(TAG, "Flutter engine not available")
            Toast.makeText(this, "App not ready, please try again", Toast.LENGTH_SHORT).show()
            finish()
            return
        }
        
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.key_manager/keyboard"
        )
        
        // Load contacts and show picker
        loadContactsAndShowPicker()
    }
    
    private fun loadContactsAndShowPicker() {
        methodChannel?.invokeMethod("listContacts", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                contacts = result as? List<Map<String, Any>>
                if (contacts.isNullOrEmpty()) {
                    Toast.makeText(
                        this@FilePickerHelperActivity,
                        "No contacts. Add one in the app first.",
                        Toast.LENGTH_LONG
                    ).show()
                    finish()
                    return
                }
                
                // Show contact picker dialog
                showContactPicker()
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                Log.e(TAG, "Error loading contacts: $errorMessage")
                Toast.makeText(
                    this@FilePickerHelperActivity,
                    "Error: $errorMessage",
                    Toast.LENGTH_SHORT
                ).show()
                finish()
            }
            
            override fun notImplemented() {
                Toast.makeText(
                    this@FilePickerHelperActivity,
                    "Feature not available",
                    Toast.LENGTH_SHORT
                ).show()
                finish()
            }
        })
    }
    
    private fun showContactPicker() {
        val contactsList = contacts ?: return
        val names = contactsList.map { it["name"] as? String ?: "Unknown" }.toTypedArray()
        
        AlertDialog.Builder(this)
            .setTitle("Select Recipient")
            .setItems(names) { _, which ->
                val contact = contactsList[which]
                selectedRecipientKey = contact["publicKey"] as? String
                selectedRecipientName = names[which]
                
                if (selectedRecipientKey != null) {
                    // Show file picker
                    launchFilePicker()
                } else {
                    Toast.makeText(this, "Invalid contact", Toast.LENGTH_SHORT).show()
                    finish()
                }
            }
            .setNegativeButton("Cancel") { _, _ ->
                finish()
            }
            .setOnCancelListener {
                finish()
            }
            .show()
    }
    
    private fun launchFilePicker() {
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            startActivityForResult(intent, FILE_PICKER_REQUEST)
        } catch (e: Exception) {
            Log.e(TAG, "Error launching file picker", e)
            Toast.makeText(this, "Error opening file picker", Toast.LENGTH_SHORT).show()
            finish()
        }
    }
    
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        
        if (requestCode == FILE_PICKER_REQUEST) {
            if (resultCode == RESULT_OK && data?.data != null) {
                val fileUri = data.data!!
                encryptAndShareFile(fileUri)
            } else {
                // User cancelled file picker
                finish()
            }
        }
    }
    
    private fun encryptAndShareFile(fileUri: Uri) {
        // Get file path from URI
        val filePath = getPathFromUri(fileUri)
        if (filePath == null) {
            Toast.makeText(this, "Cannot access file", Toast.LENGTH_SHORT).show()
            finish()
            return
        }
        
        // Show progress
        Toast.makeText(this, "Encrypting file for ${selectedRecipientName}...", Toast.LENGTH_SHORT).show()
        
        val args = mapOf(
            "sourceFilePath" to filePath,
            "recipientKey" to selectedRecipientKey!!
        )
        
        methodChannel?.invokeMethod("encryptFile", args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                val map = result as? Map<String, Any>
                if (map?.get("success") == true) {
                    val encryptedFilePath = map["encryptedFilePath"] as? String
                    if (encryptedFilePath != null) {
                        shareEncryptedFile(encryptedFilePath)
                    } else {
                        Toast.makeText(
                            this@FilePickerHelperActivity,
                            "Encryption failed: no output path",
                            Toast.LENGTH_SHORT
                        ).show()
                        finish()
                    }
                } else {
                    val error = map?.get("error") as? String ?: "Unknown error"
                    Toast.makeText(
                        this@FilePickerHelperActivity,
                        "Encryption failed: $error",
                        Toast.LENGTH_LONG
                    ).show()
                    finish()
                }
            }
            
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                Log.e(TAG, "Error encrypting file: $errorMessage")
                Toast.makeText(
                    this@FilePickerHelperActivity,
                    "Error: $errorMessage",
                    Toast.LENGTH_LONG
                ).show()
                finish()
            }
            
            override fun notImplemented() {
                Toast.makeText(
                    this@FilePickerHelperActivity,
                    "Encryption not available",
                    Toast.LENGTH_SHORT
                ).show()
                finish()
            }
        })
    }
    
    private fun shareEncryptedFile(filePath: String) {
        try {
            val file = java.io.File(filePath)
            val uri = androidx.core.content.FileProvider.getUriForFile(
                this,
                "${packageName}.fileprovider",
                file
            )
            
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "application/e2e"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, "Encrypted File")
                putExtra(Intent.EXTRA_TEXT, "Encrypted for ${selectedRecipientName}")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            
            startActivity(Intent.createChooser(shareIntent, "Share encrypted file"))
            
            Toast.makeText(
                this,
                "✓ File encrypted for ${selectedRecipientName}",
                Toast.LENGTH_SHORT
            ).show()
            
            // Finish after a short delay to allow share sheet to open
            window.decorView.postDelayed({ finish() }, 500)
            
        } catch (e: Exception) {
            Log.e(TAG, "Error sharing file", e)
            Toast.makeText(this, "Error sharing: ${e.message}", Toast.LENGTH_LONG).show()
            finish()
        }
    }
    
    private fun getPathFromUri(uri: Uri): String? {
        return try {
            // Copy URI content to cache file
            val cursor = contentResolver.query(uri, null, null, null, null)
            var fileName = "temp_file"
            
            cursor?.use {
                if (it.moveToFirst()) {
                    val columnIndex = it.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    if (columnIndex >= 0) {
                        fileName = it.getString(columnIndex)
                    }
                }
            }
            
            val cacheFile = java.io.File(cacheDir, fileName)
            contentResolver.openInputStream(uri)?.use { input ->
                cacheFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
            
            cacheFile.absolutePath
        } catch (e: Exception) {
            Log.e(TAG, "Error getting file path", e)
            null
        }
    }
}
