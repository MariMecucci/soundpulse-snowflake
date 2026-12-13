select nullif(trim(release_id), '') as release_id,
       nullif(trim(release_title), '') as release_title,
       try_to_date(release_date, 'YYYY-MM-DD') as release_date
from {{ source('raw', 'releases') }}
