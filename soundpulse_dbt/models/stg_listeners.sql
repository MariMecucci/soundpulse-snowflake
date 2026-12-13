select nullif(trim(listener_id), '') as listener_id,
       upper(nullif(trim(home_market), '')) as home_market,
       try_to_date(signup_date, 'YYYY-MM-DD') as signup_date
from {{ source('raw', 'listeners') }}
