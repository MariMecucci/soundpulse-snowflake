select artist_id, artist_name, origin_market
from {{ ref('stg_artists') }}
