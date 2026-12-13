select nullif(trim(track_id), '') as track_id,
       nullif(trim(artist_id), '') as artist_id,
       nullif(trim(release_id), '') as release_id,
       nullif(trim(title), '') as title,
       nullif(trim(genre), '') as genre,
       case when regexp_like(trim(duration_ms), '[0-9]+')
            then try_to_number(trim(duration_ms)) end as duration_ms
from {{ source('raw', 'tracks') }}
