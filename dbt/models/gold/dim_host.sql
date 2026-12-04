-- Une ligne par compte hôte Airbnb (avant résolution d'identité).
with dernier_lot as (
    select max(_batch_id) as batch_id from {{ source('silver', 'listings') }}
),

annonces as (
    select l.*
    from {{ source('silver', 'listings') }} l
    join dernier_lot d on l._batch_id = d.batch_id
)

select
    host_id,
    max(host_name)                                                   as host_name,
    lower(trim(max(host_name)))                                      as host_name_norm,
    min(host_since)                                                  as host_since,
    max(host_picture_url)                                            as host_picture_url,
    max(host_about)                                                  as host_about,
    max(host_is_superhost)                                           as host_is_superhost,
    count(distinct listing_id)                                       as nb_listings,
    avg(case when room_type = 'Entire home/apt' then 1.0 else 0.0 end) as pct_entire_home,
    avg(availability_365)                                            as avg_availability_365,
    avg(price)                                                       as avg_price,
    avg(case when license is not null and license <> '' then 1.0 else 0.0 end) as pct_with_license,
    sum(number_of_reviews)                                           as total_reviews,
    mode(neighbourhood)                                              as main_neighbourhood
from annonces
group by host_id
