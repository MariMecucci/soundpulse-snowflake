select
    nullif(trim(artist_id), '') as artist_id,
    nullif(trim(artist_name), '') as artist_name,
    upper(nullif(trim(origin_market), '')) as origin_market
from {{ source('raw', 'artists') }}
