package com.example.aura

import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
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
        val genresByTrackId = mutableMapOf<Long, MutableSet<String>>()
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

        contentResolver.query(
            MediaStore.Audio.Genres.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Audio.Genres._ID, MediaStore.Audio.Genres.NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndex(MediaStore.Audio.Genres._ID)
            val nameColumn = cursor.getColumnIndex(MediaStore.Audio.Genres.NAME)
            if (idColumn >= 0 && nameColumn >= 0) {
                while (cursor.moveToNext()) {
                    val genreId = cursor.getLong(idColumn)
                    val name = cursor.getString(nameColumn)?.trim().orEmpty()
                    if (name.isEmpty()) continue
                    val membersUri = MediaStore.Audio.Genres.Members.getContentUri(
                        "external",
                        genreId,
                    )
                    contentResolver.query(
                        membersUri,
                        arrayOf(MediaStore.Audio.Genres.Members.AUDIO_ID),
                        null,
                        null,
                        null,
                    )?.use { members ->
                        val audioIdColumn = members.getColumnIndex(
                            MediaStore.Audio.Genres.Members.AUDIO_ID,
                        )
                        if (audioIdColumn >= 0) {
                            while (members.moveToNext()) {
                                val trackId = members.getLong(audioIdColumn)
                                genresByTrackId.getOrPut(trackId) { mutableSetOf() }.add(name)
                            }
                        }
                    }
                }
            }
        }

        val projection = buildList {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.DISPLAY_NAME)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)

            if (android.os.Build.VERSION.SDK_INT >= 30) {
                add(MediaStore.Audio.Media.ALBUM_ARTIST)
            }

            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.DATE_ADDED)
            add(MediaStore.Audio.Media.DATA)
            add(MediaStore.Audio.Media.ALBUM_ID)
        }.toTypedArray()
        val tracks = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            "${MediaStore.Audio.Media.DATA} IS NOT NULL AND ${MediaStore.Audio.Media.DATA} != ''",
            null,
            "${MediaStore.Audio.Media.DATE_ADDED} DESC, ${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC",
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val displayNameColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val dateAddedColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
            val dataColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val albumIdColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val albumArtistColumn = if (
                android.os.Build.VERSION.SDK_INT >= 30
            ) {
                cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ARTIST)
            } else {
                -1
            }

            while (cursor.moveToNext()) {
                val id = cursor.getLong(idColumn)
                val path = cursor.getString(dataColumn) ?: continue
                val albumId = cursor.getLong(albumIdColumn)
                val albumArtist = if (albumArtistColumn >= 0) {
                    cursor.getString(albumArtistColumn).orEmpty().trim()
                } else {
                    ""
                }
                tracks.add(
                    mapOf(
                        "id" to id,
                        "title" to (cursor.getString(titleColumn).orEmpty().ifBlank { cursor.getString(displayNameColumn).orEmpty() }),
                        "artist" to cursor.getString(artistColumn).orEmpty(),
                        "album" to cursor.getString(albumColumn).orEmpty(),
                        "duration" to cursor.getLong(durationColumn),
                        "dateAdded" to cursor.getLong(dateAddedColumn),
                        "genre" to genresByTrackId[id]?.joinToString(", "),
                        "path" to path,
                        "artworkPath" to artworkByAlbumId[albumId],
                        "albumArtist" to albumArtist,
                    ),
                )

            }
        }
        return tracks
    }
}
