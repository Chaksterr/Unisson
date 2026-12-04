-- Une ligne par annonce, pour le dernier instantané chargé.
with dernier_lot as (
    select max(_batch_id) as batch_id from {{ source('silver', 'listings') }}
)

select
    l.listing_id,
    l.host_id,
    l.neighbourhood,
    l.room_type,
    l.accommodates,
    l.price,
    l.has_price,
    l.minimum_nights,
    l.availability_365,
    l.number_of_reviews,
    l.review_scores_rating,
    l.latitude,
    l.longitude,
    l.license is not null and l.license <> '' as has_license,
    l._batch_id                               as batch_id
from {{ source('silver', 'listings') }} l
join dernier_lot d on l._batch_id = d.batch_id
