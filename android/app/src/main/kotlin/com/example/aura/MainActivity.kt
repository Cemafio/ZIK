package com.example.aura

import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// ---- 1 IMPORTS : ajoute ceux qui te manquent, en haut du fichier ----------
import android.content.ContentUris
import android.graphics.Bitmap
import android.os.Build
import android.util.Size
import java.io.File
import java.io.FileOutputStream

class MainActivity : AudioServiceActivity() {
    private val audioQueryExecutor = Executors.newSingleThreadExecutor()
    private val videoExecutor = Executors.newFixedThreadPool(2)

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
                    "queryLocalVideo" -> {
                        videoExecutor.execute {
                            try {
                                val videos = queryLocalVideo()
                                runOnUiThread { result.success(videos) }
                            } catch (error: SecurityException) {
                                runOnUiThread {
                                    result.error("VIDEO_PERMISSION_DENIED", "Video library access is required.", null)
                                }
                            } catch (error: Exception) {
                                runOnUiThread {
                                    result.error("VIDEO_QUERY_FAILED", error.message ?: "Unable to read videos.", null)
                                }
                            }
                        }
                    }
                    "videoThumbnail" -> {
                        val id = call.argument<Number>("id")?.toLong()
                        if (id == null) {
                            result.error("BAD_ARGS", "id is required", null)
                        } else {
                            videoExecutor.execute {
                                val path = try {
                                    videoThumbnail(id)
                                } catch (error: Exception) {
                                    null
                                }
                                runOnUiThread { result.success(path) }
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
 
    private fun queryLocalVideo(): List<Map<String, Any?>> {
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.TITLE,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.WIDTH,
            MediaStore.Video.Media.HEIGHT,
            MediaStore.Video.Media.DATA,
            MediaStore.Video.Media.DATE_ADDED,
            MediaStore.Video.Media.BUCKET_DISPLAY_NAME,
        )
        val videos = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
            projection,
            "${MediaStore.Video.Media.DATA} IS NOT NULL AND ${MediaStore.Video.Media.DATA} != '' AND ${MediaStore.Video.Media.DURATION} > 0",
            null,
            "${MediaStore.Video.Media.DATE_ADDED} DESC",
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.TITLE)
            val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
            val durCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
            val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
            val widthCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.WIDTH)
            val heightCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.HEIGHT)
            val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATA)
            val addedCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_ADDED)
            val bucketCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.BUCKET_DISPLAY_NAME)
    
            while (cursor.moveToNext()) {
                val path = cursor.getString(dataCol) ?: continue
                videos.add(
                    mapOf(
                        "id" to cursor.getLong(idCol),
                        "title" to cursor.getString(titleCol).orEmpty()
                            .ifBlank { cursor.getString(nameCol).orEmpty() },
                        "duration" to cursor.getLong(durCol),
                        "size" to cursor.getLong(sizeCol),
                        "width" to cursor.getInt(widthCol),
                        "height" to cursor.getInt(heightCol),
                        "path" to path,
                        "dateAdded" to cursor.getLong(addedCol),
                        "folder" to cursor.getString(bucketCol).orEmpty(),
                    ),
                )
            }
        }
        return videos
    }    
    @Suppress("DEPRECATION")
    private fun videoThumbnail(id: Long): String? {
        val dir = File(cacheDir, "video_thumbs").apply { mkdirs() }
        val file = File(dir, "$id.jpg")
        if (file.exists() && file.length() > 0) return file.absolutePath
    
        val uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
        val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            contentResolver.loadThumbnail(uri, Size(480, 270), null)
        } else {
            MediaStore.Video.Thumbnails.getThumbnail(
                contentResolver,
                id,
                MediaStore.Video.Thumbnails.MINI_KIND,
                null,
            )
        }
        if (bitmap == null) return null
        FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it) }
        return file.absolutePath
    }
}
