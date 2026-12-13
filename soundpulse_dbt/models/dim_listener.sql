select listener_id, home_market, signup_date
from {{ ref('stg_listeners') }}
