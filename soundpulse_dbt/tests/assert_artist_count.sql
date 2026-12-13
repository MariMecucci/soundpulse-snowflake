-- Clean baseline contains exactly 30 artists.
select count(*) as actual_rows
from {{ ref('dim_artist') }}
having count(*) <> 30
