package com.angelogerminario.noteduo

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Android's side of the `noteduo/vault_access` channel (app/lib/platform/folder_access.dart; iOS
// and the Mac have their own VaultAccess.swift): a folder anywhere on the phone's storage as a
// vault (internal 1312). The app reads and writes every vault by its path (dart:io: the index,
// git, the file watcher), so it asks for All files access (Android 11 and later; the storage
// permission before), then the system's folder picker names the folder and its path is kept
// (the "bookmark", as on Windows and Linux). Created as the activity is: its result launchers
// must be registered before it starts.
class VaultAccess(private val activity: FlutterFragmentActivity) {
    private var pending: MethodChannel.Result? = null

    private val allFiles =
        activity.registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { afterAsking() }

    private val storage =
        activity.registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { afterAsking() }

    private val tree =
        activity.registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { picked ->
            val result = pending ?: return@registerForActivityResult
            pending = null
            if (picked == null) {
                result.success(null)
                return@registerForActivityResult
            }
            val path = pathOf(picked)
            if (path == null) {
                result.error(
                    "elsewhere",
                    "That folder isn't on this phone's storage (a cloud drive?). Pick one on the phone or its SD card.",
                    null,
                )
            } else {
                result.success(mapOf("path" to path, "name" to File(path).name, "bookmark" to path))
            }
        }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result)
            "open" -> open(call.argument<String>("bookmark") ?: "", result)
            "release" -> result.success(null)
            else -> result.notImplemented()
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "A folder is being picked already.", null)
            return
        }
        pending = result
        if (hasAccess()) {
            tree.launch(null)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val mine = Intent(
                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:${activity.packageName}"),
            )
            try {
                allFiles.launch(mine)
            } catch (_: ActivityNotFoundException) {
                allFiles.launch(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
            }
        } else {
            storage.launch(
                arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE),
            )
        }
    }

    /** Back from Settings or the permission's question: on to the picker, or why not. */
    private fun afterAsking() {
        val result = pending ?: return
        if (hasAccess()) {
            tree.launch(null)
        } else {
            pending = null
            result.error("denied", NO_ACCESS, null)
        }
    }

    private fun open(path: String, result: MethodChannel.Result) {
        when {
            !hasAccess() -> result.error("denied", NO_ACCESS, null)
            !File(path).isDirectory -> result.error("missing", "There is no folder at $path any more.", null)
            else -> result.success(mapOf("path" to path, "token" to ""))
        }
    }

    private fun hasAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

    companion object {
        const val NO_ACCESS =
            "Note Duo needs All files access to open a folder: Settings › Apps › Note Duo › Permissions › Files."

        /**
         * The path of a folder the picker gave: the phone's storage (`primary:Documents/notes`), an SD
         * card (`1A2B-3C4D:notes`) or Downloads (`raw:/storage/…`); null for a cloud drive's.
         */
        fun pathOf(tree: Uri): String? {
            val id = DocumentsContract.getTreeDocumentId(tree)
            return when (tree.authority) {
                "com.android.externalstorage.documents" -> storagePath(id, Environment.getExternalStorageDirectory().path)
                "com.android.providers.downloads.documents" -> when {
                    id.startsWith("raw:") -> id.removePrefix("raw:")
                    id == "downloads" ->
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).path
                    else -> null
                }
                else -> null
            }
        }

        /** `primary:Documents/notes` under [primary] (the phone's own storage), another volume under /storage. */
        fun storagePath(id: String, primary: String): String {
            val volume = id.substringBefore(':')
            val rest = id.substringAfter(':', "").trim('/')
            val root = if (volume == "primary") primary else "/storage/$volume"
            return if (rest.isEmpty()) root else "$root/$rest"
        }
    }
}
