SELECT * FROM {{ ref('classified_events') }}
WHERE event_status = 'DUPLICATE'
