package com.example.aura

import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val audioQueryExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aura/local_music")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAndroidSdk" -> result.success(android.os.Build.VERSION.SDK_INT)
                    "queryLocalAudio" -> {
                        audioQueryExecutor.execute {
                            try {
                                val tracks = queryLocalAudio()
                                runOnUiThread { result.success(tracks) }
                            } catch (error: SecurityException) {
                                runOnUiThread {
                                    result.error("MUSIC_PERMISSION_DENIED", "Audio library access is required.", null)
                                }
                            } catch (error: Exception) {
                                runOnUiThread {
                                    result.error("MUSIC_QUERY_FAILED", error.message ?: "Unable to read audio files.", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun queryLocalAudio(): List<Map<String, Any?>> {
        val artworkByAlbumId = mutableMapOf<Long, String>()
        contentResolver.query(
            MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Audio.Albums._ID, MediaStore.Audio.Albums.ALBUM_ART),
            null,
            null,
            null,
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndex(MediaStore.Audio.Albums._ID)
            val artColumn = cursor.getColumnIndex(MediaStore.Audio.Albums.ALBUM_ART)
            if (idColumn >= 0 && artColumn >= 0) {
                while (cursor.moveToNext()) {
                    val path = cursor.getString(artColumn)
                    if (!path.isNullOrBlank()) artworkByAlbumId[cursor.getLong(idColumn)] = path
                }
            }
        }

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.ALBUM_ID,
        )
        val tracks = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            "${MediaStore.Audio.Media.DATA} IS NOT NULL AND ${MediaStore.Audio.Media.DATA} != ''",
            null,
            "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC",
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val displayNameColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val dataColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val albumIdColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)

            while (cursor.moveToNext()) {
                val id = cursor.getLong(idColumn)
                val path = cursor.getString(dataColumn) ?: continue
                val albumId = cursor.getLong(albumIdColumn)
                tracks.add(
                    mapOf(
                        "id" to id,
                        "title" to (cursor.getString(titleColumn).orEmpty().ifBlank { cursor.getString(displayNameColumn).orEmpty() }),
                        "artist" to cursor.getString(artistColumn).orEmpty(),
                        "album" to cursor.getString(albumColumn).orEmpty(),
                        "duration" to cursor.getLong(durationColumn),
                        "path" to path,
                        "artworkPath" to artworkByAlbumId[albumId],
                    ),
                )
            }
        }
        return tracks
    }
}
