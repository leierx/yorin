package shiori.domain.media.repository

import kotlinx.coroutines.flow.Flow
import shiori.domain.media.model.MediaEpisode
import shiori.domain.media.model.MediaHistory

interface MediaEpisodeRepository {

    suspend fun getByMediaId(mediaId: Long): List<MediaEpisode>

    fun getByMediaIdAsFlow(mediaId: Long): Flow<List<MediaEpisode>>

    suspend fun getByMediaIds(mediaIds: List<Long>): Map<Long, List<MediaEpisode>>

    /** @return the new ids, in order. */
    suspend fun insert(episodes: List<MediaEpisode>): List<Long>

    suspend fun update(episode: MediaEpisode)

    /** Removes episode rows (duplicates merged by sync). */
    suspend fun delete(ids: List<Long>) {}

    suspend fun updateUrl(id: Long, url: String): Unit = throw UnsupportedOperationException()

    /**
     * "Watching from": the title and its episode rows on the new source, in one transaction. When anything throws
     * (or [beforeCommit] does), the title stays on its old source with its old rows.
     */
    suspend fun move(move: MediaEpisodeMove, beforeCommit: () -> Unit = {}): Unit =
        throw UnsupportedOperationException()

    suspend fun updateProgress(id: Long, seen: Boolean, positionMs: Long, durationMs: Long)

    suspend fun getHistoryByMediaIds(mediaIds: List<Long>): Map<Long, List<MediaHistory>>

    suspend fun upsertHistory(episodeId: Long, lastSeen: Long, watchDurationMs: Long)

    /** Drops the watch history rows of these titles' episodes; watched marks and progress stay. */
    suspend fun deleteHistoryByMediaIds(mediaIds: List<Long>)
}

/**
 * A title moving to [sourceId]/[url]: [removeMediaId] is a row already there for it (browsed, never kept), [deletes]
 * the rows the new source doesn't have, [updates] stored rows taking new addresses (progress kept), [inserts] new ones.
 */
data class MediaEpisodeMove(
    val mediaId: Long,
    val sourceId: Long,
    val url: String,
    val removeMediaId: Long? = null,
    val deletes: List<Long> = emptyList(),
    val updates: List<MediaEpisode> = emptyList(),
    val inserts: List<MediaEpisode> = emptyList(),
)
