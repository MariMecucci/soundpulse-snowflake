select track_id, artist_id, release_id, title, genre, duration_ms
from {{ ref('stg_tracks') }}
