select release_id, release_title, release_date
from {{ ref('stg_releases') }}
