select nullif(trim(listener_id), '') as listener_id,
       nullif(trim(plan), '') as plan,
       try_to_date(valid_from, 'YYYY-MM-DD') as valid_from,
       try_to_date(nullif(trim(valid_to), ''), 'YYYY-MM-DD') as valid_to,
       nullif(trim(valid_to), '') is not null
         and try_to_date(nullif(trim(valid_to), ''), 'YYYY-MM-DD') is null as invalid_end_date
from {{ source('raw', 'subscriptions') }}
