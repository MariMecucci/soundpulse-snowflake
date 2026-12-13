-- Baseline-only counts and subscription interval integrity.
-- Intervals are half-open: [valid_from, valid_to); NULL end is open-ended.
with listeners as (
    select * from {{ ref('dim_listener') }}
), subscriptions as (
    select * from {{ ref('stg_subscriptions') }}
), intervals as (
    select *, lead(valid_from) over (
        partition by listener_id order by valid_from, valid_to nulls last
    ) as next_start
    from subscriptions
), checks as (
    select 'LISTENER_COUNT' as check_name, count(*) as actual, 2000 as expected
    from listeners
    union all select 'SUBSCRIPTION_COUNT', count(*), 2400 from subscriptions
    union all select 'INVALID_MARKET', count(*), 0 from listeners
    where home_market is null or home_market not in ('BR','KR','US','GB','JP','FR','DE','MX','CA','AU')
    union all select 'INVALID_SUBSCRIPTION', count(*), 0 from subscriptions
    where plan is null or plan not in ('Free','Premium') or valid_from is null
       or invalid_end_date or (valid_to is not null and valid_to <= valid_from)
    union all select 'DUPLICATE_SUBSCRIPTION_KEY', count(*), 0 from (
        select listener_id, valid_from from subscriptions
        group by listener_id, valid_from having count(*) > 1
    ) as duplicates
    union all select 'OVERLAPPING_SUBSCRIPTIONS', count(*), 0 from intervals
    where next_start is not null and (valid_to is null or next_start < valid_to)
)
select * from checks where actual <> expected
